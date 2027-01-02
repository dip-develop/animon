# SPDX-License-Identifier: Apache-2.0
"""Numpy-native INT8 artifact emission (issue #18, step B, decision D-A).

An artifact is a directory with two files:

``model.npz`` -- flat int8/float64 arrays, keys sorted for determinism:

- ``W<i>_q`` int8 weight codes and ``W<i>_s`` float64 per-output-channel
  scales for every layer (``i`` = 0.. for hidden layers), plus ``Wa_q``/``Wa_s``
  and ``Ws_q``/``Ws_s`` for the action and scalar heads.
- ``b<i>``, ``ba``, ``bs`` float64 biases (added post-dequant, see
  :mod:`animon_training.export.quantization`).
- ``spec_<name>_scale`` float64 and ``spec_<name>_zero_point`` int64 for each
  calibrated tensor boundary, ``<name>`` in ``input``, ``hidden_<i>``,
  ``head_action``, ``head_scalar``.

``meta.json`` -- deterministic metadata sidecar (sorted keys, fixed indent, no
timestamps): the contract fields from docs/model_contract.md and the firmware
model_data README (``schema_version``, ``manifest_hash``, ``dataset_hash``,
``input_size``, ``output_size``, ``quantization``, ``target_runtime``) plus the
quantization details (schemes, calibration method, row count).

Determinism: ``np.savez`` writes zip entries with a fixed 1980 timestamp and
preserves the argument order, so saving sorted keys makes identical inputs
produce byte-identical files; meta.json is plain deterministic JSON. The real
``.tflite`` flatbuffer is deferred to a follow-up paired with the firmware
loader choice (issue #15).
"""

from __future__ import annotations

import hashlib
import json
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import numpy as np
import yaml

from ..models.mlp import MLP
from .config import ExportConfig
from .contract import mlp_config_from_params, validate_params
from .quantization import (
    ActivationQuantSpec,
    QuantizedMLP,
    dequantize_weights,
)

MODEL_FILE = "model.npz"
META_FILE = "meta.json"

# Fallback when the manifest carries no model.quantization.target_runtime;
# docs/model_contract.md names TFLM as the primary runtime.
DEFAULT_TARGET_RUNTIME = "tflm"


def sha256_file(path: str | Path) -> str:
    """Hex sha256 digest of a file's bytes, for meta.json sidecar hashes."""
    digest = hashlib.sha256()
    with Path(path).open("rb") as handle:
        for chunk in iter(lambda: handle.read(65536), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _manifest_schema_version(manifest_path: Path) -> str:
    with manifest_path.open(encoding="utf-8") as handle:
        manifest = yaml.safe_load(handle) or {}
    version = manifest.get("schema_version")
    if not isinstance(version, str) or not version:
        raise ValueError(f"manifest {manifest_path}: missing schema_version string")
    return version


def _artifact_arrays(qnet: QuantizedMLP) -> dict[str, np.ndarray]:
    arrays: dict[str, np.ndarray] = {}
    for key, codes in qnet.weight_q.items():
        arrays[f"{key}_q"] = np.asarray(codes, dtype=np.int8)
        arrays[f"{key}_s"] = np.asarray(qnet.weight_scales[key], dtype=np.float64)
    for key, bias in qnet.biases.items():
        arrays[key] = np.asarray(bias, dtype=np.float64)
    for name, spec in qnet.activation_specs.items():
        arrays[f"spec_{name}_scale"] = np.array(spec.scale, dtype=np.float64)
        arrays[f"spec_{name}_zero_point"] = np.array(spec.zero_point, dtype=np.int64)
    return {key: arrays[key] for key in sorted(arrays)}


def build_artifact(
    qnet: QuantizedMLP,
    *,
    manifest_path: str | Path,
    dataset_path: str | Path,
    config: ExportConfig,
    output_dir: str | Path,
    n_calibration_rows: int,
) -> dict[str, Any]:
    """Write ``model.npz`` + ``meta.json`` into ``output_dir`` and return meta.

    The float parameters themselves are validated upstream by
    :func:`animon_training.export.contract.validate_params`; emission only needs
    the quantized model. Raises OSError when the output directory cannot be
    written and ValueError when the manifest lacks a schema_version.
    """
    out = Path(output_dir)
    out.mkdir(parents=True, exist_ok=True)

    np.savez(out / MODEL_FILE, **_artifact_arrays(qnet))

    meta: dict[str, Any] = {
        "schema_version": _manifest_schema_version(Path(manifest_path)),
        "manifest_hash": sha256_file(manifest_path),
        "dataset_hash": sha256_file(dataset_path),
        "input_size": qnet.config.input_size,
        "output_size": qnet.config.action_size + qnet.config.scalar_size,
        "quantization": "int8",
        "target_runtime": config.target_runtime or DEFAULT_TARGET_RUNTIME,
        "weight_scheme": config.weight_scheme,
        "activation_scheme": config.activation_scheme,
        "calibration_method": config.calibration_method,
        "n_calibration_rows": int(n_calibration_rows),
    }
    meta_text = json.dumps(meta, indent=2, sort_keys=True) + "\n"
    (out / META_FILE).write_text(meta_text, encoding="utf-8")
    return meta


@dataclass(frozen=True)
class LoadedArtifact:
    """An artifact read back from disk.

    Attributes:
        qnet: QDQ simulation rebuilt from the stored int8 codes and specs;
            its ``predict``/``forward_qdq`` mirror the emitted model exactly.
        params: Float64 parameters (dequantized weights + biases) as stored.
        meta: The parsed ``meta.json`` sidecar, as-is for fidelity gates.
    """

    qnet: QuantizedMLP
    params: dict[str, np.ndarray] = field(default_factory=dict)
    meta: dict[str, Any] = field(default_factory=dict)


def load_artifact(artifact_dir: str | Path) -> LoadedArtifact:
    """Read an artifact directory back into a :class:`LoadedArtifact`.

    Rebuilds float64 parameters by dequantizing the stored int8 codes and
    re-applies the stored activation specs. The reloaded ``qnet`` carries the
    stored int8 codes and scales verbatim (not re-derived from the float
    weights), so its predictions match the emitted model bit for bit even when
    a re-quantized scale would differ by 1 ulp. Raises OSError for a
    missing/incomplete directory and ValueError for inconsistent contents.
    """
    path = Path(artifact_dir)
    with np.load(path / MODEL_FILE) as npz:
        arrays = {key: npz[key] for key in npz.files}
    meta = json.loads((path / META_FILE).read_text(encoding="utf-8"))

    params: dict[str, np.ndarray] = {}
    specs: dict[str, ActivationQuantSpec] = {}
    spec_names: set[str] = set()
    for key, array in arrays.items():
        if key.endswith("_q"):
            layer = key[:-2]
            params[layer] = dequantize_weights(array, arrays[f"{layer}_s"])
        elif key.startswith("spec_") and key.endswith("_scale"):
            name = key[len("spec_") : -len("_scale")]
            zero_point_key = f"spec_{name}_zero_point"
            if zero_point_key not in arrays:
                raise ValueError(
                    f"artifact is missing activation spec key '{zero_point_key}' "
                    f"for '{name}'"
                )
            spec_names.add(name)
            specs[name] = ActivationQuantSpec(
                scale=float(arrays[key]),
                zero_point=int(arrays[zero_point_key]),
            )
        elif key.endswith("_s"):
            continue
        elif key.startswith("spec_") and key.endswith("_zero_point"):
            continue
        else:
            params[key] = array

    config = mlp_config_from_params(params)
    params = validate_params(params, config)
    model = MLP(config)
    model.params = params
    qnet = QuantizedMLP(model, specs)
    qnet.weight_q = {}
    qnet.weight_scales = {}
    for key, array in arrays.items():
        if key.endswith("_q"):
            layer = key[:-2]
            qnet.weight_q[layer] = np.asarray(array, dtype=np.int8)
            qnet.weight_scales[layer] = np.asarray(
                arrays[f"{layer}_s"], dtype=np.float64
            )
    return LoadedArtifact(qnet=qnet, params=params, meta=meta)
