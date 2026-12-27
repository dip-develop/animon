# SPDX-License-Identifier: Apache-2.0
"""Tests for the train/val split and the minibatch training loop."""

from pathlib import Path

import numpy as np
import pytest

from animon_training.data.loader import DatasetArrays, load_dataset
from animon_training.data.split import (
    slice_dataset,
    split_dataset,
    split_indices,
    train_fraction_from_manifest,
)
from animon_training.models.mlp import MLPConfig
from animon_training.train import run_training

REPO_ROOT = Path(__file__).resolve().parents[2]
TINY_SAMPLE = REPO_ROOT / "examples" / "datasets" / "tiny_sample.jsonl"
BASIC_MANIFEST = REPO_ROOT / "examples" / "manifests" / "basic.yaml"


def synthetic_dataset(n: int, seed: int = 0) -> DatasetArrays:
    """Random features with random one-hot action labels (memorizable)."""
    rng = np.random.default_rng(seed)
    X = rng.uniform(0.0, 1.0, size=(n, 17))
    y_actions = np.zeros((n, 7), dtype=np.float64)
    y_actions[np.arange(n), rng.integers(0, 7, size=n)] = 1.0
    y_scalars = rng.uniform(0.0, 1.0, size=(n, 2))
    return DatasetArrays(X=X, y_actions=y_actions, y_scalars=y_scalars)


# --- split ---------------------------------------------------------------


@pytest.mark.filterwarnings("ignore:validation side")
@pytest.mark.parametrize("n", [5, 10, 37, 100])
def test_split_sizes_match_ratio(n):
    train_idx, val_idx = split_indices(n, 0.9, np.random.default_rng(0))
    assert len(train_idx) == round(n * 0.9)
    assert len(val_idx) == n - round(n * 0.9)
    assert len(set(train_idx.tolist()) & set(val_idx.tolist())) == 0
    assert sorted(train_idx.tolist() + val_idx.tolist()) == list(range(n))


@pytest.mark.filterwarnings("ignore:validation side")
def test_split_10_rows_gives_9_1():
    train_idx, val_idx = split_indices(10, 0.9, np.random.default_rng(0))
    assert (len(train_idx), len(val_idx)) == (9, 1)


def test_split_deterministic_for_seed():
    a = split_indices(50, 0.9, np.random.default_rng(7))
    b = split_indices(50, 0.9, np.random.default_rng(7))
    assert np.array_equal(a[0], b[0])
    assert np.array_equal(a[1], b[1])


def test_split_different_seeds_differ():
    a = split_indices(50, 0.9, np.random.default_rng(1))
    b = split_indices(50, 0.9, np.random.default_rng(2))
    assert not np.array_equal(a[0], b[0])


def test_split_slice_dataset_preserves_rows():
    data = synthetic_dataset(30)
    train_idx, val_idx = split_indices(30, 0.9, np.random.default_rng(0))
    train, val = slice_dataset(data, train_idx), slice_dataset(data, val_idx)
    assert train.X.shape == (27, 17)
    assert val.y_scalars.shape == (3, 2)
    assert np.array_equal(train.X[0], data.X[train_idx[0]])


def test_split_dataset_helper():
    data = synthetic_dataset(30)
    train, val = split_dataset(data, 0.9, np.random.default_rng(0))
    assert train.X.shape[0] + val.X.shape[0] == 30


@pytest.mark.parametrize("n", [0, 1])
def test_split_too_small_raises(n):
    with pytest.raises(ValueError, match="at least 2"):
        split_indices(n, 0.9, np.random.default_rng(0))


def test_split_empty_val_side_raises():
    # round(2 * 0.9) == 2 leaves the val side empty.
    with pytest.raises(ValueError, match="empty side"):
        split_indices(2, 0.9, np.random.default_rng(0))


@pytest.mark.parametrize("fraction", [0.0, 1.0, -0.5, 1.5])
def test_split_invalid_fraction_raises(fraction):
    with pytest.raises(ValueError, match="train_fraction"):
        split_indices(10, fraction, np.random.default_rng(0))


def test_split_tiny_val_side_warns():
    with pytest.warns(UserWarning, match="validation side"):
        split_indices(12, 0.9, np.random.default_rng(0))


def test_train_fraction_from_manifest():
    assert train_fraction_from_manifest(BASIC_MANIFEST) == 0.9


# --- training loop -------------------------------------------------------


def _train_kwargs():
    return dict(epochs=5, batch_size=8, learning_rate=0.01, seed=0, scalar_weight=1.0)


def test_training_same_seed_identical_history():
    data = synthetic_dataset(64)
    h1 = run_training(data, MLPConfig(hidden_layers=(16,)), **_train_kwargs())
    h2 = run_training(data, MLPConfig(hidden_layers=(16,)), **_train_kwargs())
    assert h1.train_losses == h2.train_losses
    assert h1.val_losses == h2.val_losses


def test_training_different_seeds_differ():
    data = synthetic_dataset(64)
    kwargs = _train_kwargs()
    h1 = run_training(data, MLPConfig(hidden_layers=(16,)), **kwargs)
    h2 = run_training(data, MLPConfig(hidden_layers=(16,)), **{**kwargs, "seed": 1})
    assert h1.train_losses != h2.train_losses


def test_training_loss_decreases():
    data = synthetic_dataset(64)
    history = run_training(
        data,
        MLPConfig(hidden_layers=(16,)),
        epochs=300,
        batch_size=16,
        learning_rate=0.05,
        seed=0,
    )
    assert history.train_losses[-1] < history.train_losses[0]


def test_training_history_structure():
    data = synthetic_dataset(32)
    history = run_training(data, epochs=3, batch_size=8, learning_rate=0.01)
    assert history.epochs == 3
    assert len(history.train_losses) == 3
    assert len(history.val_losses) == 3
    assert all(np.isfinite(v) for v in history.train_losses)
    assert all(np.isfinite(v) for v in history.val_losses)


def test_training_invalid_hyperparams_raise():
    data = synthetic_dataset(16)
    with pytest.raises(ValueError, match="epochs"):
        run_training(data, epochs=0)
    with pytest.raises(ValueError, match="batch_size"):
        run_training(data, epochs=1, batch_size=0)
    with pytest.raises(ValueError, match="learning_rate"):
        run_training(data, epochs=1, learning_rate=0.0)


def test_training_tiny_sample_warns_and_runs():
    # tiny_sample.jsonl has 12 rows -> 11/1 split; the tiny val side warns
    # but must not fail the run.
    data = load_dataset(TINY_SAMPLE)
    assert data.X.shape[0] == 12
    with pytest.warns(UserWarning, match="validation side"):
        history = run_training(data, epochs=2, batch_size=4, learning_rate=0.01, seed=0)
    assert len(history.train_losses) == 2


def test_training_manifest_fraction_resolution():
    data = synthetic_dataset(30)
    history = run_training(
        data, epochs=1, batch_size=8, learning_rate=0.01, manifest_path=BASIC_MANIFEST
    )
    assert len(history.val_losses) == 1
