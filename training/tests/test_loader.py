# SPDX-License-Identifier: Apache-2.0
"""Tests for the JSONL dataset loader."""

import json
from pathlib import Path

import numpy as np
import pytest

from animon_training.data.loader import (
    DatasetValidationError,
    load_dataset,
)

REPO_ROOT = Path(__file__).parents[2]
REAL_DATASET = REPO_ROOT / "examples" / "datasets" / "tiny_sample.jsonl"
REAL_MANIFEST = REPO_ROOT / "examples" / "manifests" / "basic.yaml"


def valid_row(**overrides):
    row = {f"x{i}": 0.5 for i in range(17)}
    row["x16"] = 0.25
    actions = [1 / 7] * 7
    for i, value in enumerate(actions):
        row[f"y{i}"] = value
    row["y7"] = 0.3
    row["y8"] = 0.6
    row.update(overrides)
    return row


def write_jsonl(tmp_path, rows, name="data.jsonl"):
    path = tmp_path / name
    with path.open("w", encoding="utf-8") as handle:
        for row in rows:
            if isinstance(row, str):
                handle.write(row + "\n")
            else:
                handle.write(json.dumps(row) + "\n")
    return path


def test_happy_path(tmp_path):
    path = write_jsonl(tmp_path, [valid_row(), valid_row(x0=0.9)])
    result = load_dataset(path)
    assert result.X.shape == (2, 17)
    assert result.y_actions.shape == (2, 7)
    assert result.y_scalars.shape == (2, 2)
    assert result.X.dtype == np.float64
    assert result.X[0, 0] == 0.5
    assert result.X[1, 0] == 0.9


def test_malformed_json(tmp_path):
    path = write_jsonl(tmp_path, ['{"x0": 0.5, broken'])
    with pytest.raises(DatasetValidationError, match="line 1"):
        load_dataset(path)


def test_missing_key(tmp_path):
    row = valid_row()
    del row["x3"]
    path = write_jsonl(tmp_path, [row])
    with pytest.raises(DatasetValidationError, match="missing keys x3"):
        load_dataset(path)


def test_extra_key(tmp_path):
    path = write_jsonl(tmp_path, [valid_row(x17=0.1)])
    with pytest.raises(DatasetValidationError, match="unexpected keys x17"):
        load_dataset(path)


def test_x16_out_of_range(tmp_path):
    path = write_jsonl(tmp_path, [valid_row(x16=1.5)])
    with pytest.raises(DatasetValidationError, match="x16.*out of range"):
        load_dataset(path)


def test_x_out_of_range(tmp_path):
    path = write_jsonl(tmp_path, [valid_row(x7=-0.1)])
    with pytest.raises(DatasetValidationError, match="x7.*out of range"):
        load_dataset(path)


def test_scalar_out_of_range(tmp_path):
    path = write_jsonl(tmp_path, [valid_row(y8=1.2)])
    with pytest.raises(DatasetValidationError, match="y8.*out of range"):
        load_dataset(path)


def test_action_sum_violation(tmp_path):
    row = valid_row()
    row["y0"] += 0.01
    path = write_jsonl(tmp_path, [row])
    with pytest.raises(DatasetValidationError, match="sum to 1"):
        load_dataset(path)


def test_non_finite_value(tmp_path):
    path = tmp_path / "data.jsonl"
    row = valid_row()
    row["x5"] = float("nan")
    path.write_text(json.dumps(row) + "\n", encoding="utf-8")
    with pytest.raises(DatasetValidationError, match="finite"):
        load_dataset(path)


def test_non_numeric_value(tmp_path):
    path = write_jsonl(tmp_path, [valid_row(x2="half")])
    with pytest.raises(DatasetValidationError, match="must be a number"):
        load_dataset(path)


def test_error_message_contains_line_number(tmp_path):
    rows = [valid_row(), valid_row(), valid_row(y7=5.0)]
    path = write_jsonl(tmp_path, rows)
    with pytest.raises(DatasetValidationError, match="line 3"):
        load_dataset(path)


def test_real_tiny_sample():
    result = load_dataset(REAL_DATASET)
    assert result.X.shape[1] == 17
    assert result.X.shape[0] > 0
    assert np.all(np.abs(result.y_actions.sum(axis=1) - 1.0) <= 1e-3)


def test_manifest_format_guard(tmp_path):
    manifest = tmp_path / "manifest.yaml"
    manifest.write_text("dataset:\n  format: csv\n", encoding="utf-8")
    path = write_jsonl(tmp_path, [valid_row()])
    with pytest.raises(DatasetValidationError, match="format must be 'jsonl'"):
        load_dataset(path, manifest_path=manifest)


def test_manifest_ranges_override_defaults(tmp_path):
    manifest = tmp_path / "manifest.yaml"
    manifest.write_text(
        "dataset:\n  format: jsonl\ninputs:\n"
        "  - { name: hunger, index: 7, range: [0.0, 2.0] }\n",
        encoding="utf-8",
    )
    path = write_jsonl(tmp_path, [valid_row(x7=1.5)])
    result = load_dataset(path, manifest_path=manifest)
    assert result.X[0, 7] == 1.5


def test_min_samples_warning_and_suppression(tmp_path):
    manifest = tmp_path / "manifest.yaml"
    manifest.write_text(
        "dataset:\n  format: jsonl\n  min_samples: 10000\n", encoding="utf-8"
    )
    path = write_jsonl(tmp_path, [valid_row()])

    with pytest.warns(UserWarning, match="min_samples"):
        load_dataset(path, manifest_path=manifest)

    with pytest.raises(DatasetValidationError, match="min_samples"):
        load_dataset(path, manifest_path=manifest, strict_min_samples=True)


def test_real_manifest_min_samples_warns(tmp_path):
    path = write_jsonl(tmp_path, [valid_row()])
    with pytest.warns(UserWarning):
        load_dataset(path, manifest_path=REAL_MANIFEST)
