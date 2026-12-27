# SPDX-License-Identifier: Apache-2.0
"""Typed configuration for INT8 post-training quantization export.

Defaults follow the operator-approved scheme (issue #18, decision D-B):
per-output-channel symmetric int8 weights and per-tensor asymmetric uint8
activations, calibrated with min/max over the training split (decision D-C).
"""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
from typing import Any

import yaml

WEIGHT_SCHEME_PER_CHANNEL_SYMMETRIC_INT8 = "per_channel_symmetric_int8"
ACTIVATION_SCHEME_PER_TENSOR_ASYMMETRIC_UINT8 = "per_tensor_asymmetric_uint8"

CALIBRATION_METHOD_MIN_MAX = "min_max"
CALIBRATION_METHOD_PERCENTILE = "percentile"

# Mirrors the manifest schema enum (PR #24) and the firmware model_data README.
TARGET_RUNTIMES = ("tflm", "espdl")

MIN_CALIBRATION_ROWS = 64


@dataclass(frozen=True)
class ExportConfig:
    """Quantization and calibration settings for the INT8 export.

    Attributes:
        weight_scheme: Weight quantization scheme; only
            ``"per_channel_symmetric_int8"`` is supported (scale per output
            channel, zero-point 0).
        activation_scheme: Activation quantization scheme; only
            ``"per_tensor_asymmetric_uint8"`` is supported (uint8 with a
            clamped zero-point over the observed range).
        calibration_method: How activation ranges are observed:
            ``"min_max"`` (default) or ``"percentile"``.
        calibration_percentile: Tail percentile used when
            ``calibration_method == "percentile"``; clips that fraction off
            both tails symmetrically (e.g. 99.9 keeps the 0.1%..99.9% range).
        min_calibration_rows: Hard floor on calibration rows (decision D-C);
            :func:`animon_training.export.calibrate.calibrate` raises below it.
        target_runtime: Deployment runtime recorded for the artifact; must be
            ``"tflm"`` or ``"espdl"`` when set.
    """

    weight_scheme: str = WEIGHT_SCHEME_PER_CHANNEL_SYMMETRIC_INT8
    activation_scheme: str = ACTIVATION_SCHEME_PER_TENSOR_ASYMMETRIC_UINT8
    calibration_method: str = CALIBRATION_METHOD_MIN_MAX
    calibration_percentile: float = 99.9
    min_calibration_rows: int = MIN_CALIBRATION_ROWS
    target_runtime: str | None = None

    def __post_init__(self) -> None:
        if self.weight_scheme != WEIGHT_SCHEME_PER_CHANNEL_SYMMETRIC_INT8:
            raise ValueError(
                f"unsupported weight_scheme {self.weight_scheme!r}, "
                f"expected {WEIGHT_SCHEME_PER_CHANNEL_SYMMETRIC_INT8!r}"
            )
        if self.activation_scheme != ACTIVATION_SCHEME_PER_TENSOR_ASYMMETRIC_UINT8:
            raise ValueError(
                f"unsupported activation_scheme {self.activation_scheme!r}, "
                f"expected {ACTIVATION_SCHEME_PER_TENSOR_ASYMMETRIC_UINT8!r}"
            )
        if self.calibration_method not in (
            CALIBRATION_METHOD_MIN_MAX,
            CALIBRATION_METHOD_PERCENTILE,
        ):
            raise ValueError(
                f"unsupported calibration_method {self.calibration_method!r}, "
                f"expected 'min_max' or 'percentile'"
            )
        if not 50.0 < self.calibration_percentile < 100.0:
            raise ValueError(
                f"calibration_percentile must be in (50, 100), "
                f"got {self.calibration_percentile}"
            )
        if self.min_calibration_rows < 1:
            raise ValueError(
                f"min_calibration_rows must be >= 1, got {self.min_calibration_rows}"
            )
        if (
            self.target_runtime is not None
            and self.target_runtime not in TARGET_RUNTIMES
        ):
            raise ValueError(
                f"unsupported target_runtime {self.target_runtime!r}, "
                f"expected one of {TARGET_RUNTIMES}"
            )

    @classmethod
    def from_dict(cls, data: dict[str, Any] | None) -> "ExportConfig":
        """Build a config from a plain mapping, ignoring unknown keys."""
        return cls(
            **{k: v for k, v in (data or {}).items() if k in cls.__annotations__}
        )

    @classmethod
    def from_manifest(cls, manifest_path: str | Path) -> "ExportConfig":
        """Build a config from a manifest's ``model.quantization`` block.

        Falls back to the defaults when the block is absent. Validates that
        ``format`` is ``int8`` and, when present, that ``target_runtime`` is a
        supported runtime; other keys in the block are ignored here.
        """
        with Path(manifest_path).open(encoding="utf-8") as handle:
            manifest = yaml.safe_load(handle) or {}
        block = (manifest.get("model") or {}).get("quantization") or {}

        fmt = block.get("format", "int8")
        if fmt != "int8":
            raise ValueError(
                f"unsupported quantization format {fmt!r}, expected 'int8'"
            )

        return cls(target_runtime=block.get("target_runtime"))
