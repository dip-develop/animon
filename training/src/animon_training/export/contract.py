# SPDX-License-Identifier: Apache-2.0
"""Contract validation of model parameters against the manifest architecture.

The firmware artifact contract (docs/model_contract.md) fixes the I/O shape:
17 inputs, a softmax action head and a sigmoid scalar head. This module checks
that a checkpoint's parameter dict (keys ``W<i>``/``b<i>`` for hidden layers,
``Wa``/``ba`` and ``Ws``/``bs`` for the heads) matches the architecture the
manifest describes, in float64, before anything is quantized or emitted.

target_runtime validation lives in :class:`animon_training.export.config.ExportConfig`
(``__post_init__``), which enforces the manifest schema enum from PR #24.
"""

from __future__ import annotations

import re
from collections.abc import Mapping
from typing import Any

import numpy as np

from ..models.mlp import MLPConfig

_HIDDEN_KEY = re.compile(r"^W(\d+)$")


def expected_param_shapes(config: MLPConfig) -> dict[str, tuple[int, ...]]:
    """Parameter key -> expected shape for an MLP with this config.

    Weight matrices are (fan_in, fan_out); biases are 1-D over fan_out. The
    action head is ``Wa``/``ba``, the scalar head ``Ws``/``bs``.
    """
    sizes = [config.input_size, *config.hidden_layers]
    shapes: dict[str, tuple[int, ...]] = {}
    for i, (fan_in, fan_out) in enumerate(zip(sizes[:-1], sizes[1:])):
        shapes[f"W{i}"] = (fan_in, fan_out)
        shapes[f"b{i}"] = (fan_out,)
    last = sizes[-1]
    shapes["Wa"] = (last, config.action_size)
    shapes["ba"] = (config.action_size,)
    shapes["Ws"] = (last, config.scalar_size)
    shapes["bs"] = (config.scalar_size,)
    return shapes


def validate_params(
    params: Mapping[str, Any], config: MLPConfig
) -> dict[str, np.ndarray]:
    """Check ``params`` against ``config``; return them as float64 arrays.

    Raises ValueError naming the offending key when the key set differs, a
    dtype is not float64, or a shape does not match the manifest architecture
    (input_size -> hidden layers -> action/scalar heads).
    """
    expected = expected_param_shapes(config)

    missing = sorted(set(expected) - set(params))
    if missing:
        raise ValueError(
            f"checkpoint is missing parameter key(s): {', '.join(missing)}; "
            f"expected keys for this architecture: {', '.join(sorted(expected))}"
        )
    extra = sorted(set(params) - set(expected))
    if extra:
        raise ValueError(
            f"checkpoint has unexpected parameter key(s): {', '.join(extra)}"
        )

    arch = (
        f"input_size={config.input_size}, hidden_layers={list(config.hidden_layers)}, "
        f"action_size={config.action_size}, scalar_size={config.scalar_size}"
    )
    result: dict[str, np.ndarray] = {}
    for key in expected:
        array = np.asarray(params[key])
        if array.dtype != np.float64:
            raise ValueError(f"parameter '{key}' must be float64, got {array.dtype}")
        if array.shape != expected[key]:
            raise ValueError(
                f"parameter '{key}' has shape {array.shape}, expected "
                f"{expected[key]} for this manifest architecture ({arch})"
            )
        if not np.isfinite(array).all():
            raise ValueError(f"parameter '{key}' must contain only finite values")
        result[key] = array
    return result


def mlp_config_from_params(params: Mapping[str, np.ndarray]) -> MLPConfig:
    """Infer the :class:`MLPConfig` from a validated parameter dict's shapes.

    Used to rebuild a float model from an artifact without re-reading the
    manifest. Raises ValueError when the dict does not carry at least one
    hidden weight matrix plus both heads.
    """
    hidden_indices = sorted(
        int(match.group(1)) for key in params if (match := _HIDDEN_KEY.match(key))
    )
    if not hidden_indices or hidden_indices != list(range(len(hidden_indices))):
        raise ValueError(
            f"cannot infer architecture: expected contiguous hidden keys "
            f"W0..W<n>, got {sorted(params)}"
        )
    required = {"W0", "Wa", "Ws"}
    missing = sorted(required - set(params))
    if missing:
        raise ValueError(
            f"cannot infer architecture, missing key(s): {', '.join(missing)}"
        )

    sizes = [np.asarray(params["W0"]).shape[0]]
    for i in hidden_indices:
        sizes.append(np.asarray(params[f"W{i}"]).shape[1])
    return MLPConfig(
        input_size=sizes[0],
        hidden_layers=tuple(sizes[1:]),
        action_size=int(np.asarray(params["Wa"]).shape[1]),
        scalar_size=int(np.asarray(params["Ws"]).shape[1]),
    )
