# SPDX-License-Identifier: Apache-2.0
"""JSONL dataset loader with hand-rolled schema validation.

Rows mirror ``schemas/dataset.schema.json``: exactly 26 keys (x0..x16,
y0..y8), all finite numbers. The y0..y6 sum-to-one rule (within 1e-3) is
not part of the JSON schema file; it mirrors the tolerance enforced by
``dataset_lint`` and is checked here explicitly.

Dataset rows are already normalized by the exporters, so this loader never
re-applies normalization. The manifest is used only for format checks,
per-input range overrides (falling back to schema defaults) and the
min_samples advisory warning.
"""

from __future__ import annotations

import json
import math
import warnings
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
import yaml

INPUT_KEYS = [f"x{i}" for i in range(17)]
ACTION_KEYS = [f"y{i}" for i in range(7)]
SCALAR_KEYS = ["y7", "y8"]
ALL_KEYS = INPUT_KEYS + ACTION_KEYS + SCALAR_KEYS

DEFAULT_INPUT_RANGE: dict[str, tuple[float, float]] = {
    **{key: (0.0, 1.0) for key in INPUT_KEYS[:16]},
    "x16": (-1.0, 1.0),
}

ACTION_SUM_TOLERANCE = 1e-3


class DatasetValidationError(ValueError):
    """Raised when a dataset row or manifest violates the expected schema."""


@dataclass(frozen=True)
class DatasetArrays:
    X: np.ndarray
    y_actions: np.ndarray
    y_scalars: np.ndarray


def _require_finite_number(row: dict[str, Any], key: str, line_no: int) -> float:
    value = row[key]
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise DatasetValidationError(
            f"line {line_no}: key '{key}' must be a number, got {value!r}"
        )
    number = float(value)
    if not math.isfinite(number):
        raise DatasetValidationError(
            f"line {line_no}: key '{key}' must be finite, got {value!r}"
        )
    return number


def _check_range(
    row: dict[str, Any],
    key: str,
    line_no: int,
    bounds: tuple[float, float],
) -> None:
    value = row[key]
    low, high = bounds
    if not (low <= value <= high):
        raise DatasetValidationError(
            f"line {line_no}: key '{key}'={value!r} out of range [{low}, {high}]"
        )


def _parse_row(line: str, line_no: int) -> dict[str, Any]:
    try:
        row = json.loads(line)
    except json.JSONDecodeError as exc:
        raise DatasetValidationError(f"line {line_no}: malformed JSON ({exc})") from exc
    if not isinstance(row, dict):
        raise DatasetValidationError(
            f"line {line_no}: expected a JSON object, got {type(row).__name__}"
        )

    missing = [key for key in ALL_KEYS if key not in row]
    if missing:
        raise DatasetValidationError(
            f"line {line_no}: missing keys {', '.join(missing)}"
        )
    extra = sorted(set(row) - set(ALL_KEYS))
    if extra:
        raise DatasetValidationError(
            f"line {line_no}: unexpected keys {', '.join(extra)}"
        )

    for key in ALL_KEYS:
        _require_finite_number(row, key, line_no)
    return row


def _validate_row_values(
    row: dict[str, Any], line_no: int, input_ranges: dict[str, tuple[float, float]]
) -> None:
    for key in INPUT_KEYS:
        _check_range(row, key, line_no, input_ranges[key])
    for key in SCALAR_KEYS:
        _check_range(row, key, line_no, (0.0, 1.0))

    action_sum = sum(row[key] for key in ACTION_KEYS)
    if abs(action_sum - 1.0) > ACTION_SUM_TOLERANCE:
        raise DatasetValidationError(
            f"line {line_no}: y0..y6 must sum to 1 within {ACTION_SUM_TOLERANCE}, got {action_sum!r}"
        )


def _load_manifest_ranges(manifest_path: Path) -> dict[str, tuple[float, float]]:
    with manifest_path.open(encoding="utf-8") as handle:
        manifest = yaml.safe_load(handle)
    ranges = dict(DEFAULT_INPUT_RANGE)
    for entry in manifest.get("inputs", []):
        index = entry.get("index")
        if index is None or not 0 <= index <= 16:
            continue
        bounds = entry.get("range")
        if bounds and len(bounds) == 2:
            ranges[f"x{index}"] = (float(bounds[0]), float(bounds[1]))
    return ranges


def load_dataset(
    dataset_path: str | Path,
    manifest_path: str | Path | None = None,
    strict_min_samples: bool = False,
) -> DatasetArrays:
    """Load and validate a JSONL dataset.

    ``strict_min_samples`` controls the advisory warning when the row count
    is below the manifest's ``dataset.min_samples``: with False (default) a
    warning is emitted via :mod:`warnings`; with True it becomes an error.
    Set it to False in tests and smoke runs that use small fixtures.

    Row order is preserved; no shuffling happens here.
    """
    dataset_path = Path(dataset_path)
    input_ranges = DEFAULT_INPUT_RANGE
    min_samples: int | None = None

    if manifest_path is not None:
        with Path(manifest_path).open(encoding="utf-8") as handle:
            manifest = yaml.safe_load(handle)
        dataset_block = manifest.get("dataset", {}) or {}
        fmt = dataset_block.get("format")
        if fmt != "jsonl":
            raise DatasetValidationError(
                f"manifest dataset.format must be 'jsonl', got {fmt!r}"
            )
        min_samples = dataset_block.get("min_samples")
        input_ranges = _load_manifest_ranges(Path(manifest_path))

    X_rows: list[list[float]] = []
    actions_rows: list[list[float]] = []
    scalars_rows: list[list[float]] = []

    with dataset_path.open(encoding="utf-8") as handle:
        for line_no, line in enumerate(handle, start=1):
            if not line.strip():
                continue
            row = _parse_row(line, line_no)
            _validate_row_values(row, line_no, input_ranges)
            X_rows.append([row[key] for key in INPUT_KEYS])
            actions_rows.append([row[key] for key in ACTION_KEYS])
            scalars_rows.append([row[key] for key in SCALAR_KEYS])

    if not X_rows:
        raise DatasetValidationError(f"{dataset_path}: dataset contains no rows")

    if min_samples is not None and len(X_rows) < min_samples:
        message = (
            f"dataset has {len(X_rows)} rows, below manifest min_samples "
            f"of {min_samples}"
        )
        if strict_min_samples:
            raise DatasetValidationError(message)
        warnings.warn(message, stacklevel=2)

    return DatasetArrays(
        X=np.asarray(X_rows, dtype=np.float64),
        y_actions=np.asarray(actions_rows, dtype=np.float64),
        y_scalars=np.asarray(scalars_rows, dtype=np.float64),
    )
