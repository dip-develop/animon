# SPDX-License-Identifier: Apache-2.0
"""Calibration pass that derives activation quantization specs from data.

Runs the float MLP over the training split (decision D-C), observes the
per-tensor activation range of every tensor boundary -- input, each hidden
activation and both head outputs -- and turns those ranges into asymmetric
uint8 specs. Deterministic: no RNG, fixed tensor order.
"""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np

from ..data.loader import DatasetArrays
from ..models.mlp import MLP
from .config import (
    CALIBRATION_METHOD_MIN_MAX,
    CALIBRATION_METHOD_PERCENTILE,
    ExportConfig,
)
from .quantization import (
    ActivationQuantSpec,
    activation_spec_from_range,
    constant_activation_spec,
)


@dataclass(frozen=True)
class CalibrationResult:
    """Outcome of a calibration pass.

    Attributes:
        activation_specs: Spec per tensor boundary, keyed ``"input"``,
            ``"hidden_<i>"``, ``"head_action"``, ``"head_scalar"``.
        observed_ranges: The (lo, hi) range each spec was derived from, for
            reporting and fidelity diagnostics.
        n_rows: Number of calibration rows observed.
    """

    activation_specs: dict[str, ActivationQuantSpec]
    observed_ranges: dict[str, tuple[float, float]]
    n_rows: int


def _observe_range(values: np.ndarray, config: ExportConfig) -> tuple[float, float]:
    if config.calibration_method == CALIBRATION_METHOD_PERCENTILE:
        p = config.calibration_percentile
        lo = float(np.percentile(values, 100.0 - p))
        hi = float(np.percentile(values, p))
    else:
        lo = float(values.min())
        hi = float(values.max())
    return lo, hi


def _spec_from_range(lo: float, hi: float) -> ActivationQuantSpec:
    if lo == hi:
        return constant_activation_spec(lo)
    return activation_spec_from_range(lo, hi)


def calibrate(
    model: MLP,
    data: DatasetArrays,
    config: ExportConfig | None = None,
) -> CalibrationResult:
    """Collect activation ranges over ``data`` and build quantization specs.

    ``data`` must be the training split (decision D-C). Raises ValueError when
    it has fewer than ``config.min_calibration_rows`` rows (default 64), so a
    degenerate calibration can never silently produce bad scales.
    """
    config = config if config is not None else ExportConfig()

    n_rows = int(data.X.shape[0])
    if n_rows < config.min_calibration_rows:
        raise ValueError(
            f"calibration needs at least {config.min_calibration_rows} rows, "
            f"got {n_rows}; pass a larger training split or lower "
            f"min_calibration_rows explicitly"
        )

    X = np.asarray(data.X, dtype=np.float64)
    params = model.params

    tensors: dict[str, np.ndarray] = {"input": X}
    h = X
    for i in range(model.n_hidden):
        z = h @ params[f"W{i}"] + params[f"b{i}"]
        h = np.maximum(z, 0.0)
        tensors[f"hidden_{i}"] = h

    za = h @ params["Wa"] + params["ba"]
    zs = h @ params["Ws"] + params["bs"]
    tensors["head_action"] = za
    tensors["head_scalar"] = zs

    specs: dict[str, ActivationQuantSpec] = {}
    ranges: dict[str, tuple[float, float]] = {}
    for name, values in tensors.items():
        lo, hi = _observe_range(values, config)
        ranges[name] = (lo, hi)
        specs[name] = _spec_from_range(lo, hi)

    return CalibrationResult(
        activation_specs=specs, observed_ranges=ranges, n_rows=n_rows
    )
