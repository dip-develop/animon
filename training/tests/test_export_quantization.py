# SPDX-License-Identifier: Apache-2.0
"""Tests for the pure-numpy INT8 quantization core (issue #18, step A).

Fixtures use a seeded 512-row synthetic dataset (decision D-C): the committed
tiny sample has only 12 rows and cannot pass the calibration guard.
"""

import numpy as np
import pytest

from animon_training.data.loader import DatasetArrays
from animon_training.export import (
    ActivationQuantSpec,
    ExportConfig,
    QuantizedMLP,
    activation_spec_from_range,
    calibrate,
    constant_activation_spec,
    dequantize_activation,
    dequantize_weights,
    quantize_activation,
    quantize_activation_per_tensor,
    quantize_weights_per_channel,
)
from animon_training.models.mlp import MLP


def _synthetic_dataset(n_rows: int = 512, seed: int = 7) -> DatasetArrays:
    """Seeded fixture with loader-valid ranges: x0..x15 in [0, 1], x16 in [-1, 1]."""
    rng = np.random.default_rng(seed)
    X = rng.uniform(0.0, 1.0, size=(n_rows, 16))
    X = np.column_stack([X, rng.uniform(-1.0, 1.0, size=n_rows)])
    y_actions = np.zeros((n_rows, 7), dtype=np.float64)
    y_actions[np.arange(n_rows), rng.integers(0, 7, size=n_rows)] = 1.0
    y_scalars = rng.uniform(0.0, 1.0, size=(n_rows, 2))
    return DatasetArrays(X=X, y_actions=y_actions, y_scalars=y_scalars)


def _small_weight_mlp(seed: int = 3) -> MLP:
    """Untrained MLP with weights scaled down so QDQ error stays small."""
    net = MLP(rng=np.random.default_rng(seed))
    for key, value in net.params.items():
        if key.startswith("W"):
            net.params[key] = value * 0.3
    return net


def test_weight_quant_round_trip_and_scales():
    W = np.array([[1.0, -2.0], [3.0, 0.5], [-4.0, 0.25]])
    q, scales = quantize_weights_per_channel(W)

    assert q.dtype == np.int8
    assert q.shape == W.shape
    np.testing.assert_allclose(scales, [4.0 / 127.0, 2.0 / 127.0], rtol=1e-12)

    deq = dequantize_weights(q, scales)
    # Round-to-nearest bounds the per-element error by half a scale step.
    np.testing.assert_allclose(deq, W, atol=np.max(scales) / 2.0 + 1e-9)


def test_weight_quant_all_zero_channel_is_safe():
    W = np.array([[1.0, 0.0], [-3.0, 0.0]])
    q, scales = quantize_weights_per_channel(W)

    assert scales[1] == 1.0  # documented fallback for all-zero channels
    assert np.all(q[:, 1] == 0)
    np.testing.assert_allclose(dequantize_weights(q, scales)[:, 1], 0.0)


def test_activation_spec_known_range():
    spec = activation_spec_from_range(-1.0, 3.0)
    assert spec.scale == pytest.approx(4.0 / 255.0)
    assert spec.zero_point == 64  # round(1.0 / (4/255)) = round(63.75)

    x = np.array([-1.0, -0.3, 0.0, 1.7, 3.0])
    deq = dequantize_activation(quantize_activation(x, spec), spec)
    np.testing.assert_allclose(deq, x, atol=spec.scale / 2.0 + 1e-9)


def test_activation_quant_constant_tensor_is_safe():
    for value in (3.0, -3.0):
        x = np.full(8, value)
        q, spec = quantize_activation_per_tensor(x)
        assert spec.scale == 1.0
        assert 0 <= spec.zero_point <= 255
        deq = dequantize_activation(q, spec)
        np.testing.assert_allclose(deq, x, atol=0.5 + 1e-9)

    out_of_range = constant_activation_spec(1000.0)
    assert 0 <= out_of_range.zero_point <= 255


def test_quantized_mlp_output_shape_and_closeness():
    net = _small_weight_mlp()
    calib = calibrate(net, _synthetic_dataset())
    qnet = QuantizedMLP(net, calib.activation_specs)

    rng = np.random.default_rng(11)
    X = rng.uniform(0.0, 1.0, size=(64, 17))
    p_a_q, p_s_q = qnet.predict(X)
    p_a_f, p_s_f = net.predict(X)

    assert p_a_q.shape == (64, 7)
    assert p_s_q.shape == (64, 2)
    np.testing.assert_allclose(p_a_q.sum(axis=1), 1.0, atol=1e-12)
    assert np.all((p_s_q >= 0.0) & (p_s_q <= 1.0))

    # Documented bound: with weights scaled to 0.3x and calibrated ranges,
    # QDQ probabilities stay within 0.05 of the float model per element.
    assert np.max(np.abs(p_a_q - p_a_f)) < 0.05
    assert np.max(np.abs(p_s_q - p_s_f)) < 0.05


def test_calibration_guard_below_min_rows():
    net = _small_weight_mlp()
    tiny = _synthetic_dataset(n_rows=63)
    with pytest.raises(ValueError, match="at least 64 rows"):
        calibrate(net, tiny)

    ok = _synthetic_dataset(n_rows=64)
    result = calibrate(net, ok)
    assert result.n_rows == 64


def test_calibration_produces_finite_specs():
    net = _small_weight_mlp()
    result = calibrate(net, _synthetic_dataset())

    expected_keys = {"input", "hidden_0", "hidden_1", "head_action", "head_scalar"}
    assert set(result.activation_specs) == expected_keys
    for name, spec in result.activation_specs.items():
        assert np.isfinite(spec.scale) and spec.scale > 0.0, name
        assert isinstance(spec.zero_point, int) and 0 <= spec.zero_point <= 255, name
    for lo, hi in result.observed_ranges.values():
        assert lo <= hi


def test_calibration_percentile_method_finite():
    net = _small_weight_mlp()
    config = ExportConfig(calibration_method="percentile", calibration_percentile=99.0)
    result = calibrate(net, _synthetic_dataset(), config)
    for spec in result.activation_specs.values():
        assert np.isfinite(spec.scale) and spec.scale > 0.0


def test_determinism_identical_specs_and_outputs():
    net = _small_weight_mlp()
    data = _synthetic_dataset()

    calib_a = calibrate(net, data)
    calib_b = calibrate(net, data)
    for name in calib_a.activation_specs:
        spec_a: ActivationQuantSpec = calib_a.activation_specs[name]
        spec_b = calib_b.activation_specs[name]
        assert spec_a.scale == spec_b.scale
        assert spec_a.zero_point == spec_b.zero_point

    X = np.random.default_rng(13).uniform(0.0, 1.0, size=(32, 17))
    qnet_a = QuantizedMLP(net, calib_a.activation_specs)
    qnet_b = QuantizedMLP(net, calib_b.activation_specs)
    pa_a, ps_a = qnet_a.predict(X)
    pa_b, ps_b = qnet_b.predict(X)
    assert np.array_equal(pa_a, pa_b)
    assert np.array_equal(ps_a, ps_b)


def test_export_config_rejects_unknown_scheme():
    with pytest.raises(ValueError, match="weight_scheme"):
        ExportConfig(weight_scheme="per_tensor_int16")
