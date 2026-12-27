# SPDX-License-Identifier: Apache-2.0
"""Export of trained models to INT8 artifacts (TFLM / ESP-DL).

Public surface for steps B/C: :class:`ExportConfig`, the quantization math
(:func:`quantize_weights_per_channel`, :func:`activation_spec_from_range`,
:class:`QuantizedMLP`, ...), and :func:`calibrate` with its
:class:`CalibrationResult`.
"""

from .calibrate import CalibrationResult, calibrate
from .config import (
    ACTIVATION_SCHEME_PER_TENSOR_ASYMMETRIC_UINT8,
    CALIBRATION_METHOD_MIN_MAX,
    CALIBRATION_METHOD_PERCENTILE,
    ExportConfig,
    MIN_CALIBRATION_ROWS,
    TARGET_RUNTIMES,
    WEIGHT_SCHEME_PER_CHANNEL_SYMMETRIC_INT8,
)
from .quantization import (
    ActivationQuantSpec,
    QuantizedMLP,
    activation_spec_from_range,
    constant_activation_spec,
    dequantize_activation,
    dequantize_weights,
    quantize_activation,
    quantize_activation_per_tensor,
    quantize_weights_per_channel,
)

__all__ = [
    "ACTIVATION_SCHEME_PER_TENSOR_ASYMMETRIC_UINT8",
    "CALIBRATION_METHOD_MIN_MAX",
    "CALIBRATION_METHOD_PERCENTILE",
    "ActivationQuantSpec",
    "CalibrationResult",
    "ExportConfig",
    "MIN_CALIBRATION_ROWS",
    "QuantizedMLP",
    "TARGET_RUNTIMES",
    "WEIGHT_SCHEME_PER_CHANNEL_SYMMETRIC_INT8",
    "activation_spec_from_range",
    "calibrate",
    "constant_activation_spec",
    "dequantize_activation",
    "dequantize_weights",
    "quantize_activation",
    "quantize_activation_per_tensor",
    "quantize_weights_per_channel",
]
