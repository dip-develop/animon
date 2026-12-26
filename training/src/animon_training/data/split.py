# SPDX-License-Identifier: Apache-2.0
"""Deterministic train/validation splitting for loaded datasets.

The split is a pure shuffle of row indices driven by the injected
``np.random.Generator``, so a given seed always yields the same partition.
Row order inside each side follows the shuffled draw order (not sorted).

Size policy: ``n_train = round(n * train_fraction)``; both sides must be
non-empty or the split raises ValueError. A validation side of at most
``TINY_VAL_ROWS`` rows is allowed but warns -- small exported fixtures
(e.g. ``examples/datasets/tiny_sample.jsonl`` with 12 rows) legitimately
produce a 1-2 row val side, and failing there would block smoke runs.
"""

from __future__ import annotations

import warnings
from pathlib import Path

import numpy as np
import yaml

from .loader import DatasetArrays

DEFAULT_TRAIN_FRACTION = 0.9
TINY_VAL_ROWS = 2


def train_fraction_from_manifest(manifest_path: str | Path) -> float:
    """Read ``dataset.train_val_split`` from a manifest; default to 0.9."""
    with Path(manifest_path).open(encoding="utf-8") as handle:
        manifest = yaml.safe_load(handle) or {}
    split = (manifest.get("dataset") or {}).get("train_val_split")
    if split is None:
        return DEFAULT_TRAIN_FRACTION
    if not isinstance(split, (list, tuple)) or len(split) != 2:
        raise ValueError(f"dataset.train_val_split must be [train, val], got {split!r}")
    fraction = float(split[0])
    if not 0.0 < fraction < 1.0:
        raise ValueError(
            f"dataset.train_val_split[0] must be in (0, 1), got {fraction}"
        )
    return fraction


def split_indices(
    n_samples: int, train_fraction: float, rng: np.random.Generator
) -> tuple[np.ndarray, np.ndarray]:
    """Return shuffled ``(train_indices, val_indices)`` covering ``range(n_samples)``.

    Raises ValueError when there are fewer than 2 samples, the fraction is
    not in (0, 1), or the split would leave either side empty. Warns when
    the validation side ends up with at most ``TINY_VAL_ROWS`` rows.
    """
    if n_samples < 2:
        raise ValueError(f"need at least 2 samples to split, got {n_samples}")
    if not 0.0 < train_fraction < 1.0:
        raise ValueError(f"train_fraction must be in (0, 1), got {train_fraction}")

    n_train = int(round(n_samples * train_fraction))
    n_val = n_samples - n_train
    if n_train <= 0 or n_val <= 0:
        raise ValueError(
            f"splitting {n_samples} samples at fraction {train_fraction} "
            f"leaves an empty side (train={n_train}, val={n_val})"
        )
    if n_val <= TINY_VAL_ROWS:
        warnings.warn(
            f"validation side has only {n_val} row(s); metrics on it are "
            "not statistically meaningful",
            stacklevel=2,
        )

    order = rng.permutation(n_samples)
    return order[:n_train], order[n_train:]


def slice_dataset(dataset: DatasetArrays, indices: np.ndarray) -> DatasetArrays:
    """Return a new DatasetArrays holding only the rows at ``indices``."""
    return DatasetArrays(
        X=dataset.X[indices],
        y_actions=dataset.y_actions[indices],
        y_scalars=dataset.y_scalars[indices],
    )


def split_dataset(
    dataset: DatasetArrays, train_fraction: float, rng: np.random.Generator
) -> tuple[DatasetArrays, DatasetArrays]:
    """Split a loaded dataset into ``(train, val)`` DatasetArrays."""
    n_samples = dataset.X.shape[0]
    train_idx, val_idx = split_indices(n_samples, train_fraction, rng)
    return slice_dataset(dataset, train_idx), slice_dataset(dataset, val_idx)
