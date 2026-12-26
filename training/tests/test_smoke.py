# SPDX-License-Identifier: Apache-2.0
"""End-to-end smoke test over the committed sample dataset and manifest.

Exercises the real pipeline (load -> train -> evaluate) on
``examples/datasets/tiny_sample.jsonl`` + ``examples/manifests/basic.yaml``
with no fixtures, mocks or network access. The CLI end-to-end path is already
covered in-process by ``test_cli.py::test_end_to_end_reports_metrics`` (real
files, ``--epochs 2 --seed 0``, exit code and report assertions), so this
module deliberately does not duplicate it.
"""

from __future__ import annotations

import math
import time
import warnings
from pathlib import Path

import numpy as np

from animon_training.data.loader import load_dataset
from animon_training.metrics import evaluate
from animon_training.models.mlp import MLPConfig
from animon_training.train import train_model

REPO_ROOT = Path(__file__).resolve().parents[2]
TINY_SAMPLE = REPO_ROOT / "examples" / "datasets" / "tiny_sample.jsonl"
BASIC_MANIFEST = REPO_ROOT / "examples" / "manifests" / "basic.yaml"

EPOCHS = 3
BATCH_SIZE = 8
SEED = 0


def _load_tiny_dataset():
    # The 12-row sample is below the manifest's min_samples; the advisory
    # warning is expected and suppressed for a clean smoke run.
    with warnings.catch_warnings():
        warnings.simplefilter("ignore")
        return load_dataset(TINY_SAMPLE, BASIC_MANIFEST)


def _train(dataset):
    config = MLPConfig.from_manifest(BASIC_MANIFEST)
    # The 0.9/0.1 split of 12 rows leaves a 1-row validation side; that
    # advisory warning is expected here too.
    with warnings.catch_warnings():
        warnings.simplefilter("ignore")
        return train_model(
            dataset,
            config,
            epochs=EPOCHS,
            batch_size=BATCH_SIZE,
            seed=SEED,
            manifest_path=BASIC_MANIFEST,
        )


def test_end_to_end_pipeline_on_committed_sample():
    dataset = _load_tiny_dataset()
    assert dataset.X.shape == (12, 17)

    started = time.perf_counter()
    result = _train(dataset)
    elapsed = time.perf_counter() - started

    history = result.history
    assert history.epochs == EPOCHS
    assert len(history.train_losses) == EPOCHS
    assert len(history.val_losses) == EPOCHS
    for loss in history.train_losses + history.val_losses:
        assert math.isfinite(loss)

    report = evaluate(result.model, result.val)
    assert 0.0 <= report.action_accuracy <= 1.0
    assert 0.0 <= report.ece <= 1.0
    assert 0.0 <= report.brier <= 1.0
    assert report.n_samples == result.val.X.shape[0] > 0

    # Sanity guard: the whole pipeline on 12 rows must stay far below any
    # CI timeout; 10 s is generous for float64 numpy on this size.
    assert elapsed < 10.0


def test_same_seed_produces_identical_training():
    dataset = _load_tiny_dataset()

    first = _train(dataset).history.train_losses
    second = _train(dataset).history.train_losses

    assert first == second
    assert all(np.isfinite(loss) for loss in first)
