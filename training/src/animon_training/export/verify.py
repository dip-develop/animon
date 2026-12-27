# SPDX-License-Identifier: Apache-2.0
"""Host-side fidelity gate: INT8 QDQ drift against the float64 model.

The QDQ simulation (:class:`animon_training.export.quantization.QuantizedMLP`)
is what an int8 kernel computes on device, so the export is only trustworthy if
its predictions stay close to the float64 model's. This module measures that gap
on a held-out input matrix and applies the documented tolerances below.

Metrics (all on probabilities after softmax/sigmoid, matching
:meth:`animon_training.models.mlp.MLP.predict`'s output layout):

* **Action head**: max/mean absolute probability deviation over the 7 action
  dims, plus argmax agreement -- the fraction of samples where both models pick
  the same action index. Ties resolve to the first maximal index
  (``np.argmax``), matching :func:`animon_training.metrics.action_accuracy`.
* **Scalar head**: max/mean absolute deviation over the 2 sigmoid values.
* **All outputs**: max/mean absolute error pooled over the 9 outputs, and the
  per-sample worst output so a single bad row is visible instead of averaged away.

Gate tolerances (module constants, overridable per call):

``MAX_ABS_PROB_DEVIATION = 0.05``
    Measured on the seeded 512x17 synthetic fixture (decision D-C) across model
    seeds and 1-200 training epochs: healthy exports stay at or below 0.040
    (typically <= 0.014 once trained), while corrupted weight codes land at
    0.53-0.79. The bound therefore passes real INT8 PTQ with headroom and still
    rejects gross breakage.
``MIN_ARGMAX_AGREEMENT = 0.95``
    Healthy exports measured 0.96-1.00 on the same sweep; multiplying every
    weight scale by 10 drops agreement to 0.50. This is the most sensitive of
    the two numbers because near-tie logits flip under quantization noise, so a
    failure here with small probability deviations usually means borderline
    decisions rather than a broken artifact -- but it is exactly the behaviour
    the firmware would ship, which is why it is gated.

No I/O and no RNG happen here: the report is a pure function of the two models
and the input matrix.
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any

import numpy as np

from ..models.mlp import MLP
from .quantization import QuantizedMLP

MAX_ABS_PROB_DEVIATION = 0.05
MIN_ARGMAX_AGREEMENT = 0.95


@dataclass(frozen=True)
class FidelityReport:
    """Float-vs-QDQ deviation snapshot over one input matrix.

    Attributes:
        n_samples: Number of rows the report was computed on.
        action_max_abs_deviation: Worst absolute probability deviation over the
            7 action dims.
        action_mean_abs_error: Mean absolute error over the same dims.
        argmax_agreement: Fraction of samples whose predicted action index is
            identical in both models, in [0, 1].
        scalar_max_abs_deviation: Worst absolute deviation over the 2 sigmoid
            values.
        scalar_mean_abs_error: Mean absolute error over the same dims.
        max_abs_error: Worst absolute deviation pooled over all 9 outputs.
        mean_abs_error: Mean absolute error pooled over all 9 outputs.
        per_sample_max_abs_error: Per-row worst output deviation, shape
            ``(n_samples,)``; index i corresponds to input row i.
    """

    n_samples: int
    action_max_abs_deviation: float
    action_mean_abs_error: float
    argmax_agreement: float
    scalar_max_abs_deviation: float
    scalar_mean_abs_error: float
    max_abs_error: float
    mean_abs_error: float
    per_sample_max_abs_error: np.ndarray

    def to_dict(self) -> dict[str, Any]:
        """JSON-safe view of the report (the per-sample array becomes a list)."""
        return {
            "n_samples": int(self.n_samples),
            "action_max_abs_deviation": float(self.action_max_abs_deviation),
            "action_mean_abs_error": float(self.action_mean_abs_error),
            "argmax_agreement": float(self.argmax_agreement),
            "scalar_max_abs_deviation": float(self.scalar_max_abs_deviation),
            "scalar_mean_abs_error": float(self.scalar_mean_abs_error),
            "max_abs_error": float(self.max_abs_error),
            "mean_abs_error": float(self.mean_abs_error),
            "per_sample_max_abs_error": [
                float(value) for value in self.per_sample_max_abs_error
            ],
        }

    def summary(self) -> str:
        """Multi-line human-readable report, gate verdict included."""
        verdict = "PASS" if check_fidelity(self) else "FAIL"
        return (
            f"fidelity report ({self.n_samples} samples)\n"
            f"  action head: max abs deviation {self.action_max_abs_deviation:.6f}, "
            f"mean {self.action_mean_abs_error:.6f}, "
            f"argmax agreement {self.argmax_agreement * 100.0:.2f}%\n"
            f"  scalar head: max abs deviation {self.scalar_max_abs_deviation:.6f}, "
            f"mean {self.scalar_mean_abs_error:.6f}\n"
            f"  all outputs: max abs error {self.max_abs_error:.6f}, "
            f"mean {self.mean_abs_error:.6f}\n"
            f"  gate: {verdict} (max abs deviation <= {MAX_ABS_PROB_DEVIATION}, "
            f"argmax agreement >= {MIN_ARGMAX_AGREEMENT})"
        )

    @property
    def passed(self) -> bool:
        """Whether the report meets the documented gate tolerances."""
        return check_fidelity(self)


def fidelity_report(
    float_model: MLP, qnet: QuantizedMLP, X: np.ndarray
) -> FidelityReport:
    """Compare ``float_model.predict`` against ``qnet.predict`` on ``X``.

    ``X`` must be a non-empty ``(n, input_size)`` matrix; both models are called
    unmodified and nothing is cached. Raises ValueError for an empty or wrongly
    shaped matrix, so a mistyped call fails loudly instead of reporting NaNs.
    """
    values = np.asarray(X, dtype=np.float64)
    if values.ndim != 2:
        raise ValueError(
            f"X must be a 2-D (n, input_size) matrix, got shape {values.shape}"
        )
    expected_in = float_model.config.input_size
    if values.shape[1] != expected_in:
        raise ValueError(
            f"X has {values.shape[1]} columns, expected {expected_in} "
            "for this model's input_size"
        )
    if values.shape[0] == 0:
        raise ValueError("X is empty; cannot compute a fidelity report on zero samples")

    action_float, scalar_float = float_model.predict(values)
    action_qdq, scalar_qdq = qnet.predict(values)

    expected_action = (values.shape[0], float_model.config.action_size)
    expected_scalar = (values.shape[0], float_model.config.scalar_size)
    if action_float.shape != expected_action or action_qdq.shape != expected_action:
        raise ValueError(
            f"action head shape mismatch: float {action_float.shape} and "
            f"qdq {action_qdq.shape}, expected {expected_action}"
        )
    if scalar_float.shape != expected_scalar or scalar_qdq.shape != expected_scalar:
        raise ValueError(
            f"scalar head shape mismatch: float {scalar_float.shape} and "
            f"qdq {scalar_qdq.shape}, expected {expected_scalar}"
        )

    action_delta = np.abs(action_qdq - action_float)
    scalar_delta = np.abs(scalar_qdq - scalar_float)
    pooled = np.concatenate([action_delta, scalar_delta], axis=1)

    return FidelityReport(
        n_samples=int(values.shape[0]),
        action_max_abs_deviation=float(action_delta.max()),
        action_mean_abs_error=float(action_delta.mean()),
        argmax_agreement=float(
            np.mean(np.argmax(action_qdq, axis=1) == np.argmax(action_float, axis=1))
        ),
        scalar_max_abs_deviation=float(scalar_delta.max()),
        scalar_mean_abs_error=float(scalar_delta.mean()),
        max_abs_error=float(pooled.max()),
        mean_abs_error=float(pooled.mean()),
        per_sample_max_abs_error=pooled.max(axis=1),
    )


def check_fidelity(
    report: FidelityReport,
    *,
    max_abs_deviation: float = MAX_ABS_PROB_DEVIATION,
    min_argmax_agreement: float = MIN_ARGMAX_AGREEMENT,
) -> bool:
    """Apply the gate tolerances to ``report``; see the module docstring.

    Both bounds must hold. Pass explicit values to tighten or relax the gate for
    a particular export instead of editing the module constants.
    """
    return (
        report.max_abs_error <= max_abs_deviation
        and report.argmax_agreement >= min_argmax_agreement
    )
