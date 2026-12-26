# SPDX-License-Identifier: Apache-2.0
"""Minibatch SGD training loop over a loaded dataset.

Plain SGD (``p -= lr * g`` using the MLP's analytic gradients) is deliberate
for this scope: the model is small, float64 and deterministic, so an adaptive
optimizer would add state and tuning without a measured benefit. Revisit if
loss plateaus on real manifests.

Reproducibility: one ``np.random.Generator`` seeded with ``seed`` drives the
whole run in a fixed consumption order -- weight init, then the train/val
split shuffle, then one permutation per epoch for batch order. Same seed and
same data always produce bit-identical histories.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path

import numpy as np

from .data.loader import DatasetArrays
from .data.split import (
    DEFAULT_TRAIN_FRACTION,
    slice_dataset,
    split_indices,
    train_fraction_from_manifest,
)
from .models.mlp import MLP, MLPConfig


@dataclass(frozen=True)
class TrainHistory:
    """Per-epoch losses; ``train_losses[i]``/``val_losses[i]`` are epoch i+1."""

    epochs: int
    train_losses: list[float] = field(default_factory=list)
    val_losses: list[float] = field(default_factory=list)


@dataclass(frozen=True)
class TrainResult:
    """Full training outcome: trained model, the split it saw, and history.

    The CLI needs the trained model and the validation slice to compute
    metrics; :func:`run_training` keeps returning only the history for
    callers that do not need them.
    """

    model: MLP
    train: DatasetArrays
    val: DatasetArrays
    history: TrainHistory


def run_training(
    dataset: DatasetArrays,
    config: MLPConfig | None = None,
    *,
    epochs: int = 10,
    batch_size: int = 64,
    learning_rate: float = 1e-3,
    seed: int = 0,
    scalar_weight: float = 1.0,
    train_fraction: float | None = None,
    manifest_path: str | Path | None = None,
) -> TrainHistory:
    """Train an MLP on ``dataset`` with seeded minibatch SGD.

    Convenience wrapper around :func:`train_model` that returns only the
    :class:`TrainHistory`; use ``train_model`` when the trained model or the
    train/val slices are needed (e.g. for post-training evaluation).
    """
    return train_model(
        dataset,
        config,
        epochs=epochs,
        batch_size=batch_size,
        learning_rate=learning_rate,
        seed=seed,
        scalar_weight=scalar_weight,
        train_fraction=train_fraction,
        manifest_path=manifest_path,
    ).history


def train_model(
    dataset: DatasetArrays,
    config: MLPConfig | None = None,
    *,
    epochs: int = 10,
    batch_size: int = 64,
    learning_rate: float = 1e-3,
    seed: int = 0,
    scalar_weight: float = 1.0,
    train_fraction: float | None = None,
    manifest_path: str | Path | None = None,
) -> TrainResult:
    """Train an MLP on ``dataset`` with seeded minibatch SGD.

    Hyperparameters come from the caller (the Step 5 CLI maps
    ``configs/default_train.yaml`` keys onto these arguments). The train/val
    split ratio is resolved in this order: explicit ``train_fraction``, then
    ``manifest_path``'s ``dataset.train_val_split``, then 0.9.

    Raises ValueError for non-positive epochs/batch_size/learning_rate or a
    dataset too small to split (see :mod:`animon_training.data.split`).
    """
    if epochs < 1:
        raise ValueError(f"epochs must be >= 1, got {epochs}")
    if batch_size < 1:
        raise ValueError(f"batch_size must be >= 1, got {batch_size}")
    if learning_rate <= 0.0:
        raise ValueError(f"learning_rate must be > 0, got {learning_rate}")

    if train_fraction is None and manifest_path is not None:
        train_fraction = train_fraction_from_manifest(manifest_path)
    if train_fraction is None:
        train_fraction = DEFAULT_TRAIN_FRACTION

    rng = np.random.default_rng(seed)
    model = MLP(config, rng=rng)

    n_samples = dataset.X.shape[0]
    train_idx, val_idx = split_indices(n_samples, train_fraction, rng)
    train = slice_dataset(dataset, train_idx)
    val = slice_dataset(dataset, val_idx)

    history = TrainHistory(epochs=epochs)
    for _ in range(epochs):
        order = rng.permutation(train.X.shape[0])
        epoch_loss = 0.0
        n_batches = 0
        for start in range(0, train.X.shape[0], batch_size):
            batch = order[start : start + batch_size]
            loss, grads = model.loss_and_grads(
                train.X[batch],
                train.y_actions[batch],
                train.y_scalars[batch],
                scalar_weight,
            )
            for key, grad in grads.items():
                model.params[key] -= learning_rate * grad
            epoch_loss += loss
            n_batches += 1
        history.train_losses.append(epoch_loss / n_batches)
        history.val_losses.append(
            model.loss(val.X, val.y_actions, val.y_scalars, scalar_weight)
        )

    return TrainResult(model=model, train=train, val=val, history=history)
