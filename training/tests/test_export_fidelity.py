# SPDX-License-Identifier: Apache-2.0
"""Tests for the host-side INT8 fidelity gate (issue #18, step C).

Thresholds are checked against the seeded 512x17 fixture (decision D-C) and
against deliberately corrupted quantization parameters, which must fail the gate.
"""

from __future__ import annotations

from pathlib import Path

import numpy as np
import pytest

from animon_training.data.loader import DatasetArrays
from animon_training.export import (
    MAX_ABS_PROB_DEVIATION,
    MIN_ARGMAX_AGREEMENT,
    ExportConfig,
    QuantizedMLP,
    build_artifact,
    calibrate,
    check_fidelity,
    fidelity_report,
    load_artifact,
)
from animon_training.models.mlp import MLP
from animon_training.train import train_model

from export_fixtures import small_weight_mlp, synthetic_dataset

REPO_ROOT = Path(__file__).resolve().parents[2]
BASIC_MANIFEST = REPO_ROOT / "examples" / "manifests" / "basic.yaml"


def _split(
    data: DatasetArrays, n_train: int = 460
) -> tuple[DatasetArrays, DatasetArrays]:
    """Deterministic train/val halves of the fixture (no shuffle needed here)."""

    def side(indices: np.ndarray) -> DatasetArrays:
        return DatasetArrays(
            X=data.X[indices],
            y_actions=data.y_actions[indices],
            y_scalars=data.y_scalars[indices],
        )

    return side(np.arange(n_train)), side(np.arange(n_train, data.X.shape[0]))


def _quantized(net: MLP, train: DatasetArrays) -> QuantizedMLP:
    calibration = calibrate(net, train)
    return QuantizedMLP(net, calibration.activation_specs)


@pytest.fixture()
def fixture_models():
    """Briefly trained model on the fixture plus its held-out rows."""
    data = synthetic_dataset()
    train, val = _split(data)
    result = train_model(data, None, epochs=3, seed=0)
    return result.model, _quantized(result.model, train), val.X


def test_report_fields_are_present_and_finite(fixture_models):
    net, qnet, X_val = fixture_models
    report = fidelity_report(net, qnet, X_val)

    assert report.n_samples == X_val.shape[0]
    for field in (
        "action_max_abs_deviation",
        "action_mean_abs_error",
        "argmax_agreement",
        "scalar_max_abs_deviation",
        "scalar_mean_abs_error",
        "max_abs_error",
        "mean_abs_error",
    ):
        value = getattr(report, field)
        assert np.isfinite(value), field
    assert report.per_sample_max_abs_error.shape == (X_val.shape[0],)
    assert np.all(np.isfinite(report.per_sample_max_abs_error))


def test_qdq_stays_within_documented_tolerances(fixture_models):
    net, qnet, X_val = fixture_models
    report = fidelity_report(net, qnet, X_val)

    # Observed on this fixture: <= 0.014 max deviation and >= 0.96 argmax
    # agreement; the gate constants leave headroom for both directions.
    assert report.max_abs_error <= MAX_ABS_PROB_DEVIATION
    assert report.argmax_agreement >= 0.96
    assert report.passed
    assert check_fidelity(report)


def test_summary_and_to_dict_are_report_ready(fixture_models):
    net, qnet, X_val = fixture_models
    report = fidelity_report(net, qnet, X_val)

    summary = report.summary()
    assert "fidelity report" in summary
    assert "gate: PASS" in summary
    assert f"{MAX_ABS_PROB_DEVIATION}" in summary

    as_dict = report.to_dict()
    assert as_dict["n_samples"] == X_val.shape[0]
    assert len(as_dict["per_sample_max_abs_error"]) == X_val.shape[0]
    assert set(as_dict) == {
        "n_samples",
        "action_max_abs_deviation",
        "action_mean_abs_error",
        "argmax_agreement",
        "scalar_max_abs_deviation",
        "scalar_mean_abs_error",
        "max_abs_error",
        "mean_abs_error",
        "per_sample_max_abs_error",
    }


def test_corrupted_weight_scales_fail_the_gate(fixture_models):
    net, qnet, X_val = fixture_models
    for key in qnet.weight_scales:
        qnet.weight_scales[key] = qnet.weight_scales[key] * 10.0

    report = fidelity_report(net, qnet, X_val)

    assert not report.passed
    assert not check_fidelity(report)
    # Saturated logits keep probabilities small but destroy the decision: the
    # argmax bound is what catches this corruption, not the deviation bound.
    assert report.argmax_agreement < MIN_ARGMAX_AGREEMENT


def test_corrupted_weight_codes_fail_the_gate(fixture_models):
    net, qnet, X_val = fixture_models
    for key in qnet.weight_q:
        qnet.weight_q[key] = np.zeros_like(qnet.weight_q[key])

    report = fidelity_report(net, qnet, X_val)

    assert not report.passed


def test_gate_tolerances_are_overridable(fixture_models):
    net, qnet, X_val = fixture_models
    report = fidelity_report(net, qnet, X_val)

    assert check_fidelity(report, max_abs_deviation=1.0, min_argmax_agreement=0.0)
    assert not check_fidelity(report, max_abs_deviation=1e-9)
    assert not check_fidelity(report, min_argmax_agreement=1.0 + 1e-9)


def test_untrained_he_init_model_still_passes():
    """The gate is not tuned to one weight scale: plain He init also passes."""
    data = synthetic_dataset()
    train, val = _split(data)
    net = MLP(rng=np.random.default_rng(5))

    report = fidelity_report(net, _quantized(net, train), val.X)

    assert report.passed


def test_fidelity_report_rejects_bad_input(fixture_models):
    net, qnet, X_val = fixture_models

    with pytest.raises(ValueError, match="2-D"):
        fidelity_report(net, qnet, X_val.ravel())
    with pytest.raises(ValueError, match="columns"):
        fidelity_report(net, qnet, X_val[:, :8])
    with pytest.raises(ValueError, match="empty"):
        fidelity_report(net, qnet, np.zeros((0, 17)))


def test_reloaded_artifact_matches_in_memory_qnet(tmp_path):
    """Round-trip: the artifact's qnet predicts bit-identically to the source."""
    data = synthetic_dataset()
    train, val = _split(data)
    net = small_weight_mlp()
    calibration = calibrate(net, train)
    qnet = QuantizedMLP(net, calibration.activation_specs)

    (tmp_path / "dataset.jsonl").write_text('{"x0": 0.5}\n', encoding="utf-8")
    build_artifact(
        qnet,
        manifest_path=BASIC_MANIFEST,
        dataset_path=tmp_path / "dataset.jsonl",
        config=ExportConfig(),
        output_dir=tmp_path / "artifact",
        n_calibration_rows=calibration.n_rows,
    )
    loaded = load_artifact(tmp_path / "artifact")

    pa_in_memory, ps_in_memory = qnet.predict(val.X)
    pa_loaded, ps_loaded = loaded.qnet.predict(val.X)
    assert np.array_equal(pa_in_memory, pa_loaded)
    assert np.array_equal(ps_in_memory, ps_loaded)

    report = fidelity_report(net, loaded.qnet, val.X)
    assert report.passed
