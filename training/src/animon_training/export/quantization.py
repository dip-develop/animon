# SPDX-License-Identifier: Apache-2.0
"""Core PTQ math: per-channel int8 weights, per-tensor uint8 activations.

Everything runs in float64 (decision D-B). The QDQ simulation quantizes then
immediately dequantizes each tensor, so a :class:`QuantizedMLP` reproduces on
host what an int8 kernel would compute on device, while staying deterministic
and RNG-free.

Bias policy: biases stay float64 and are added after the dequantized matmul,
the standard PTQ practice for small networks -- quantizing them would need a
third scale per layer for no measurable gain.
"""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np

# Private math helpers reused deliberately so the QDQ path reproduces the
# float MLP contract exactly (same softmax/sigmoid rounding).
from ..models.mlp import MLP, _sigmoid, _softmax

INT8_MAX = 127
UINT8_MAX = 255

# All-zero weight channels get scale 1.0 instead of 0: the channel quantizes
# to zeros and dequantizes back to zeros exactly, and a nonzero scale keeps
# any downstream division well-defined.
ZERO_CHANNEL_SCALE_FALLBACK = 1.0


@dataclass(frozen=True)
class ActivationQuantSpec:
    """Per-tensor asymmetric uint8 activation quantization parameters.

    ``dequantize(q) == (q - zero_point) * scale`` for q in [0, 255].
    """

    scale: float
    zero_point: int


def quantize_weights_per_channel(
    weights: np.ndarray,
) -> tuple[np.ndarray, np.ndarray]:
    """Quantize a (fan_in, fan_out) weight matrix per output channel.

    Symmetric int8: ``scale[c] = max(|weights[:, c]|) / 127``, zero-point 0.
    Returns ``(q_int8, scales)`` where ``scales`` has shape ``(fan_out,)``.
    All-zero channels fall back to scale 1.0 (see module notes).
    """
    w = np.asarray(weights, dtype=np.float64)
    amax = np.abs(w).max(axis=0)
    scales = np.where(amax > 0.0, amax / INT8_MAX, ZERO_CHANNEL_SCALE_FALLBACK)
    q = np.clip(np.round(w / scales), -INT8_MAX, INT8_MAX).astype(np.int8)
    return q, scales


def dequantize_weights(q: np.ndarray, scales: np.ndarray) -> np.ndarray:
    """Dequantize per-channel int8 weights back to float64."""
    return np.asarray(q, dtype=np.float64) * np.asarray(scales, dtype=np.float64)


def activation_spec_from_range(lo: float, hi: float) -> ActivationQuantSpec:
    """Build an asymmetric uint8 spec from an observed [lo, hi] range.

    ``scale = (hi - lo) / 255`` and ``zero_point = round(-lo / scale)``
    clamped to [0, 255]. Constant ranges (lo == hi) fall back to scale 1.0
    with a zero-point that maps the constant onto itself within [-255, 255];
    constants outside that window clamp instead of overflowing.
    """
    lo = float(lo)
    hi = float(hi)
    if hi <= lo:
        raise ValueError(f"activation range must satisfy hi > lo, got [{lo}, {hi}]")
    scale = (hi - lo) / UINT8_MAX
    zero_point = int(np.clip(round(-lo / scale), 0, UINT8_MAX))
    return ActivationQuantSpec(scale=scale, zero_point=zero_point)


def constant_activation_spec(value: float) -> ActivationQuantSpec:
    """Spec for a tensor whose observed values are all ``value``.

    Scale is fixed at 1.0; the zero-point is chosen so the constant
    dequantizes to itself when it lies in [-255, 255] (exact after rounding)
    and clamps otherwise.
    """
    value = float(value)
    if not np.isfinite(value):
        raise ValueError(f"constant activation must be finite, got {value}")
    zero_point = int(np.clip(round(-value), 0, UINT8_MAX))
    return ActivationQuantSpec(scale=1.0, zero_point=zero_point)


def quantize_activation(x: np.ndarray, spec: ActivationQuantSpec) -> np.ndarray:
    """Quantize float64 activations to uint8 with an asymmetric spec.

    ``q = clip(round(x / scale) + zero_point, 0, 255)``; values outside the
    calibrated range clamp to the nearest representable code.
    """
    x = np.asarray(x, dtype=np.float64)
    q = np.round(x / spec.scale) + spec.zero_point
    return np.clip(q, 0, UINT8_MAX).astype(np.uint8)


def dequantize_activation(q: np.ndarray, spec: ActivationQuantSpec) -> np.ndarray:
    """Dequantize uint8 activations back to float64."""
    return (np.asarray(q, dtype=np.float64) - spec.zero_point) * spec.scale


def quantize_activation_per_tensor(
    x: np.ndarray,
) -> tuple[np.ndarray, ActivationQuantSpec]:
    """Quantize a tensor with a spec derived from its own min/max.

    Constant tensors (min == max) use :func:`constant_activation_spec`.
    """
    x = np.asarray(x, dtype=np.float64)
    lo = float(x.min())
    hi = float(x.max())
    if lo == hi:
        spec = constant_activation_spec(lo)
    else:
        spec = activation_spec_from_range(lo, hi)
    return quantize_activation(x, spec), spec


class QuantizedMLP:
    """QDQ simulation of an MLP with int8 weights and uint8 activations.

    Holds per-channel int8 weight codes plus float64 scales, float64 biases
    (added post-dequant, see module notes) and an activation spec per tensor
    boundary. Supported spec keys: ``"input"``, ``"hidden_<i>"`` for each
    hidden layer, and ``"head_action"`` / ``"head_scalar"`` -- the two heads
    get separate output scales (decision D-B). A tensor without a spec is
    passed through unquantized.

    All math is float64 and deterministic; no RNG is involved.
    """

    def __init__(
        self,
        model: MLP,
        activation_specs: dict[str, ActivationQuantSpec] | None = None,
    ) -> None:
        self.config = model.config
        self.weight_q: dict[str, np.ndarray] = {}
        self.weight_scales: dict[str, np.ndarray] = {}
        self.biases: dict[str, np.ndarray] = {}
        for key, value in model.params.items():
            if key.startswith("W"):
                q, scales = quantize_weights_per_channel(value)
                self.weight_q[key] = q
                self.weight_scales[key] = scales
            else:
                self.biases[key] = np.array(value, dtype=np.float64)
        self.activation_specs: dict[str, ActivationQuantSpec] = dict(
            activation_specs or {}
        )

    def _dequant(self, key: str) -> np.ndarray:
        return dequantize_weights(self.weight_q[key], self.weight_scales[key])

    def _qdq(self, x: np.ndarray, name: str) -> np.ndarray:
        spec = self.activation_specs.get(name)
        if spec is None:
            return x
        return dequantize_activation(quantize_activation(x, spec), spec)

    def forward_float(self, X: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        """Plain float forward with dequantized weights, no activation QDQ.

        Returns ``(action_logits, scalar_logits)``; use it to isolate weight
        quantization error from the full QDQ path.
        """
        h = np.asarray(X, dtype=np.float64)
        for i in range(len(self.config.hidden_layers)):
            z = h @ self._dequant(f"W{i}") + self.biases[f"b{i}"]
            h = np.maximum(z, 0.0)
        za = h @ self._dequant("Wa") + self.biases["ba"]
        zs = h @ self._dequant("Ws") + self.biases["bs"]
        return za, zs

    def predict(self, X: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        """QDQ forward returning (action probs [N, 7], scalar probs [N, 2]).

        Mirrors :meth:`animon_training.models.mlp.MLP.predict`'s contract:
        the same 9-value output layout after softmax/sigmoid.
        """
        za, zs = self.forward_qdq(X)
        return _softmax(za), _sigmoid(zs)

    def forward_qdq(self, X: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        """Full QDQ forward; returns (action logits, scalar logits)."""
        h = self._qdq(np.asarray(X, dtype=np.float64), "input")
        for i in range(len(self.config.hidden_layers)):
            z = h @ self._dequant(f"W{i}") + self.biases[f"b{i}"]
            h = np.maximum(z, 0.0)
            h = self._qdq(h, f"hidden_{i}")
        za = h @ self._dequant("Wa") + self.biases["ba"]
        zs = h @ self._dequant("Ws") + self.biases["bs"]
        za = self._qdq(za, "head_action")
        zs = self._qdq(zs, "head_scalar")
        return za, zs
