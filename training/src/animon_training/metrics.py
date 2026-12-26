# SPDX-License-Identifier: Apache-2.0
"""Evaluation metrics for the dual-head MLP: action accuracy + calibration.

Conventions (operator decision D3):

* **Action accuracy** is top-1: argmax of predicted action probabilities vs
  argmax of the target distribution. Targets are soft distributions from the
  dataset builder's heuristic labeler, so comparing argmax-of-target is the
  convention (matching dataset_lint-style evaluation). Ties are resolved by
  ``np.argmax``, which picks the first maximal index.
* **Calibration** is computed on the sigmoid scalar head only. Sigmoid outputs
  are treated as probabilities of the positive class; targets are binarized at
  0.5 (target >= 0.5 -> positive). The two scalar dims are pooled into a
  single [2N] sample set before computing ECE and Brier: both heads share one
  training objective and identical semantics, so pooling keeps a single
  calibration number without double-counting either head.
* **ECE** uses 15 equal-width bins over [0, 1] of the predicted probability;
  empty bins are skipped, values exactly 1.0 fall into the last bin.
* **Brier score** is mean((p - y_bin)^2) over the same pooled samples, so it
  stays consistent with the ECE convention (binarized targets).

All functions take plain numpy arrays and return floats; no I/O happens here.
Empty inputs raise ``ValueError`` rather than returning NaNs, so callers get a
clear failure instead of a silently meaningless metric.
"""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np

from animon_training.data.loader import DatasetArrays
from animon_training.models.mlp import MLP

ECE_BINS = 15


@dataclass(frozen=True)
class MetricsReport:
    """Snapshot of evaluation metrics for one dataset pass."""

    action_accuracy: float
    ece: float
    brier: float
    n_samples: int


def _as_1d_floats(values: np.ndarray, name: str) -> np.ndarray:
    arr = np.asarray(values, dtype=np.float64)
    if arr.size == 0:
        raise ValueError(f"{name} is empty; cannot compute metrics on zero samples")
    return arr.ravel()


def action_accuracy(probs_actions: np.ndarray, y_actions: np.ndarray) -> float:
    """Top-1 accuracy: fraction of rows where argmax(prediction) == argmax(target).

    Targets are soft distributions; only their argmax matters. Ties in either
    prediction or target resolve to the first maximal index (``np.argmax``).
    """
    probs = np.asarray(probs_actions, dtype=np.float64)
    targets = np.asarray(y_actions, dtype=np.float64)
    if probs.size == 0 or targets.size == 0:
        raise ValueError(
            "action inputs are empty; cannot compute accuracy on zero samples"
        )
    if probs.shape != targets.shape:
        raise ValueError(
            f"shape mismatch: predictions {probs.shape} vs targets {targets.shape}"
        )
    pred = np.argmax(probs, axis=1)
    truth = np.argmax(targets, axis=1)
    return float(np.mean(pred == truth))


def ece(
    probabilities: np.ndarray,
    targets: np.ndarray,
    n_bins: int = ECE_BINS,
) -> float:
    """Expected calibration error of sigmoid probabilities against binarized targets.

    ``probabilities`` are in [0, 1]; a prediction counts as correct when its
    0.5 threshold agrees with the target's 0.5 threshold. Samples are binned by
    predicted probability into ``n_bins`` equal-width bins over [0, 1]; ECE is
    the bin-count-weighted mean of |accuracy - mean confidence|. Empty bins are
    skipped; a probability of exactly 1.0 lands in the last bin.
    """
    p = _as_1d_floats(probabilities, "probabilities")
    y = _as_1d_floats(targets, "targets")
    if p.shape != y.shape:
        raise ValueError(
            f"shape mismatch: probabilities {p.shape} vs targets {y.shape}"
        )

    y_bin = (y >= 0.5).astype(np.float64)
    correct = ((p >= 0.5).astype(np.float64) == y_bin).astype(np.float64)

    bin_idx = np.clip((p * n_bins).astype(int), 0, n_bins - 1)
    total = 0.0
    n = p.shape[0]
    for b in range(n_bins):
        mask = bin_idx == b
        count = int(mask.sum())
        if count == 0:
            continue
        gap = abs(correct[mask].mean() - p[mask].mean())
        total += count / n * gap
    return float(total)


def brier_score(probabilities: np.ndarray, targets: np.ndarray) -> float:
    """Brier score: mean((p - y_bin)^2) with targets binarized at 0.5.

    Bounded in [0, 1]; 0 means every prediction matches its binarized target
    exactly. Uses the same pooled binarization convention as :func:`ece`.
    """
    p = _as_1d_floats(probabilities, "probabilities")
    y = _as_1d_floats(targets, "targets")
    if p.shape != y.shape:
        raise ValueError(
            f"shape mismatch: probabilities {p.shape} vs targets {y.shape}"
        )
    y_bin = (y >= 0.5).astype(np.float64)
    return float(np.mean((p - y_bin) ** 2))


def evaluate(model: MLP, dataset: DatasetArrays) -> MetricsReport:
    """Run ``model.predict`` on ``dataset`` and compute all metrics.

    Scalar-head samples from both dims are pooled (see module docstring). This
    is the convenience entry point for the training CLI: it performs no I/O and
    never mutates the model or dataset.
    """
    if np.asarray(dataset.X).shape[0] == 0:
        raise ValueError("dataset has zero samples; cannot evaluate")

    probs_actions, probs_scalars = model.predict(dataset.X)
    return MetricsReport(
        action_accuracy=action_accuracy(probs_actions, dataset.y_actions),
        ece=ece(probs_scalars.ravel(), dataset.y_scalars.ravel()),
        brier=brier_score(probs_scalars.ravel(), dataset.y_scalars.ravel()),
        n_samples=int(np.asarray(dataset.X).shape[0]),
    )
