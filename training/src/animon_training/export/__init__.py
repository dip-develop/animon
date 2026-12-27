# SPDX-License-Identifier: Apache-2.0
"""Export of trained models to INT8 artifacts (TFLM / ESP-DL).

Public surface for steps B/C: :class:`ExportConfig`, the quantization math
(:func:`quantize_weights_per_channel`, :func:`activation_spec_from_range`,
:class:`QuantizedMLP`, ...), :func:`calibrate` with its
:class:`CalibrationResult`, contract validation
(:func:`validate_params`, :func:`mlp_config_from_params`) and artifact
emission (:func:`build_artifact`, :func:`load_artifact`, :func:`sha256_file`).
"""

from .artifact import (
    META_FILE,
    MODEL_FILE,
    LoadedArtifact,
    build_artifact,
    load_artifact,
    sha256_file,
)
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
from .contract import expected_param_shapes, mlp_config_from_params, validate_params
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
    "META_FILE",
    "MODEL_FILE",
    "ActivationQuantSpec",
    "CalibrationResult",
    "ExportConfig",
    "LoadedArtifact",
    "MIN_CALIBRATION_ROWS",
    "QuantizedMLP",
    "TARGET_RUNTIMES",
    "WEIGHT_SCHEME_PER_CHANNEL_SYMMETRIC_INT8",
    "activation_spec_from_range",
    "build_artifact",
    "calibrate",
    "constant_activation_spec",
    "dequantize_activation",
    "dequantize_weights",
    "expected_param_shapes",
    "load_artifact",
    "mlp_config_from_params",
    "quantize_activation",
    "quantize_activation_per_tensor",
    "quantize_weights_per_channel",
    "sha256_file",
    "validate_params",
]
