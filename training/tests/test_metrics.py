# SPDX-License-Identifier: Apache-2.0
"""Tests for action accuracy and calibration metrics (ECE + Brier)."""

import numpy as np
import pytest

from animon_training.data.loader import DatasetArrays
from animon_training.metrics import (
    MetricsReport,
    action_accuracy,
    brier_score,
    ece,
    evaluate,
)
from animon_training.models.mlp import MLP, MLPConfig


def test_action_accuracy_hand_computable():
    probs = np.array(
        [
            [0.1, 0.9, 0.0],  # argmax 1 == target 1 -> correct
            [0.7, 0.2, 0.1],  # argmax 0 != target argmax 2 -> wrong
            [0.0, 0.3, 0.7],  # argmax 2 == target 2 -> correct
        ]
    )
    targets = np.array(
        [
            [0.0, 1.0, 0.0],
            [0.1, 0.4, 0.5],
            [0.2, 0.3, 0.5],
        ]
    )
    assert action_accuracy(probs, targets) == pytest.approx(2.0 / 3.0)


def test_action_accuracy_tie_picks_first_max():
    # Predicted tie between indices 0 and 1; np.argmax resolves to index 0,
    # which does not match the target's argmax (index 1).
    probs = np.array([[0.5, 0.5, 0.0]])
    targets = np.array([[0.2, 0.6, 0.2]])
    assert action_accuracy(probs, targets) == pytest.approx(0.0)


def test_ece_zero_for_perfectly_calibrated():
    # All confidences in one bin equal the empirical accuracy of that bin.
    p = np.full(20, 0.75)
    y_bin = np.array([1.0] * 15 + [0.0] * 5)  # 75% positive, matching confidence
    assert ece(p, y_bin) == pytest.approx(0.0, abs=1e-12)


def test_ece_positive_for_overconfident():
    # All p=0.9 but only half correct -> one bin, |0.5 - 0.9| = 0.4.
    p = np.full(20, 0.9)
    y_bin = np.array([1.0] * 10 + [0.0] * 10)
    assert ece(p, y_bin) == pytest.approx(0.4)


def test_ece_skips_empty_bins():
    # Samples in two separate bins; empty bins must not dilute the result.
    # Bin(0.1): |acc 0 - conf 0.1| = 0.1; bin(0.9): |0 - 0.9| = 0.9;
    # weighted mean over the two occupied bins = 0.5.
    p = np.array([0.1, 0.9])
    y_bin = np.array([1.0, 0.0])  # low-confidence positive + high-confidence negative
    assert ece(p, y_bin) == pytest.approx(0.5)


def test_brier_bounds_and_hand_case():
    perfect_p = np.array([1.0, 0.0])
    perfect_y = np.array([1.0, 0.0])
    assert brier_score(perfect_p, perfect_y) == pytest.approx(0.0)

    # p=[1.0, 0.0] vs y_bin=[1, 1]: ((0)^2 + (1)^2) / 2 = 0.5
    assert brier_score(np.array([1.0, 0.0]), np.array([1.0, 1.0])) == pytest.approx(0.5)

    p = np.random.default_rng(0).uniform(0.0, 1.0, size=100)
    y = np.random.default_rng(1).uniform(0.0, 1.0, size=100)
    score = brier_score(p, y)
    assert 0.0 <= score <= 1.0


def test_evaluate_end_to_end_ranges():
    rng = np.random.default_rng(42)
    n = 16
    dataset = DatasetArrays(
        X=rng.uniform(0.0, 1.0, size=(n, 17)),
        y_actions=np.eye(7)[rng.integers(0, 7, size=n)].astype(np.float64),
        y_scalars=rng.uniform(0.0, 1.0, size=(n, 2)),
    )
    model = MLP(MLPConfig(), rng=np.random.default_rng(7))

    report = evaluate(model, dataset)
    assert isinstance(report, MetricsReport)
    assert report.n_samples == n
    for value in (report.action_accuracy, report.ece, report.brier):
        assert np.isfinite(value)
        assert 0.0 <= value <= 1.0


def test_empty_inputs_raise_value_error():
    empty_actions = np.empty((0, 7))
    with pytest.raises(ValueError):
        action_accuracy(empty_actions, empty_actions)
    with pytest.raises(ValueError):
        ece(np.empty(0), np.empty(0))
    with pytest.raises(ValueError):
        brier_score(np.empty(0), np.empty(0))

    model = MLP(MLPConfig(), rng=np.random.default_rng(1))
    empty_dataset = DatasetArrays(
        X=np.empty((0, 17)), y_actions=empty_actions, y_scalars=np.empty((0, 2))
    )
    with pytest.raises(ValueError):
        evaluate(model, empty_dataset)


def test_shape_mismatch_raises_value_error():
    with pytest.raises(ValueError):
        action_accuracy(np.zeros((3, 7)), np.zeros((4, 7)))
    with pytest.raises(ValueError):
        ece(np.zeros(3), np.zeros(4))
