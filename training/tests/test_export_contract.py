# SPDX-License-Identifier: Apache-2.0
"""Tests for manifest contract validation of checkpoint parameters (step B)."""

from pathlib import Path

import numpy as np
import pytest

from animon_training.export.contract import (
    expected_param_shapes,
    mlp_config_from_params,
    validate_params,
)
from animon_training.models.mlp import MLP, MLPConfig

REPO_ROOT = Path(__file__).resolve().parents[2]
BASIC_MANIFEST = REPO_ROOT / "examples" / "manifests" / "basic.yaml"


def test_valid_params_pass():
    config = MLPConfig.from_manifest(BASIC_MANIFEST)
    params = dict(MLP(config, rng=np.random.default_rng(0)).params)

    result = validate_params(params, config)

    assert set(result) == set(params)
    assert all(value.dtype == np.float64 for value in result.values())


def test_wrong_input_size_names_offending_key():
    config = MLPConfig(input_size=8)
    params = dict(MLP(config, rng=np.random.default_rng(0)).params)

    with pytest.raises(ValueError, match="W0.*shape"):
        validate_params(params, MLPConfig.from_manifest(BASIC_MANIFEST))


def test_missing_key_is_named():
    config = MLPConfig.from_manifest(BASIC_MANIFEST)
    params = dict(MLP(config, rng=np.random.default_rng(0)).params)
    del params["bs"]

    with pytest.raises(ValueError, match="missing parameter key\\(s\\): bs"):
        validate_params(params, config)


def test_wrong_head_size_names_offending_key():
    config = MLPConfig.from_manifest(BASIC_MANIFEST)
    params = dict(MLP(config, rng=np.random.default_rng(0)).params)
    params["Wa"] = np.zeros((32, 5), dtype=np.float64)

    with pytest.raises(ValueError, match="'Wa' has shape \\(32, 5\\)"):
        validate_params(params, config)


def test_extra_key_is_rejected():
    config = MLPConfig.from_manifest(BASIC_MANIFEST)
    params = dict(MLP(config, rng=np.random.default_rng(0)).params)
    params["Wx"] = np.zeros((1, 1), dtype=np.float64)

    with pytest.raises(ValueError, match="unexpected parameter key\\(s\\): Wx"):
        validate_params(params, config)


def test_non_float64_dtype_is_rejected():
    config = MLPConfig.from_manifest(BASIC_MANIFEST)
    params = dict(MLP(config, rng=np.random.default_rng(0)).params)
    params["b0"] = params["b0"].astype(np.float32)

    with pytest.raises(ValueError, match="'b0' must be float64"):
        validate_params(params, config)


def test_non_finite_param_is_rejected():
    config = MLPConfig.from_manifest(BASIC_MANIFEST)
    params = dict(MLP(config, rng=np.random.default_rng(0)).params)
    params["W0"] = params["W0"].copy()
    params["W0"][0, 0] = np.inf

    with pytest.raises(ValueError, match="'W0' must contain only finite values"):
        validate_params(params, config)


def test_expected_shapes_match_manifest_architecture():
    shapes = expected_param_shapes(MLPConfig.from_manifest(BASIC_MANIFEST))

    assert shapes["W0"] == (17, 32)
    assert shapes["W1"] == (32, 32)
    assert shapes["Wa"] == (32, 7)
    assert shapes["Ws"] == (32, 2)


def test_mlp_config_round_trip_from_params():
    config = MLPConfig(input_size=5, hidden_layers=(4,), action_size=3, scalar_size=1)
    params = dict(MLP(config, rng=np.random.default_rng(0)).params)

    inferred = mlp_config_from_params(params)

    assert inferred == config


def test_mlp_config_from_params_rejects_incomplete_dict():
    with pytest.raises(ValueError, match="contiguous hidden keys"):
        mlp_config_from_params({"Wa": np.zeros((2, 7)), "Ws": np.zeros((2, 2))})
