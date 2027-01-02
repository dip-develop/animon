# SPDX-License-Identifier: Apache-2.0
"""Tests for numpy-native INT8 artifact emission and reload (issue #18, step B)."""

import hashlib
import json
from pathlib import Path

import numpy as np
import pytest

from animon_training.export import (
    ExportConfig,
    QuantizedMLP,
    build_artifact,
    calibrate,
    load_artifact,
    sha256_file,
)

from export_fixtures import small_weight_mlp, synthetic_dataset

REPO_ROOT = Path(__file__).resolve().parents[2]
BASIC_MANIFEST = REPO_ROOT / "examples" / "manifests" / "basic.yaml"


def _qnet(seed: int = 3) -> tuple[QuantizedMLP, int]:
    net = small_weight_mlp(seed)
    calib = calibrate(net, synthetic_dataset(n_rows=128))
    return QuantizedMLP(net, calib.activation_specs), calib.n_rows


def _write_dataset(tmp_path: Path) -> Path:
    path = tmp_path / "dataset.jsonl"
    path.write_text('{"x0": 0.5}\n', encoding="utf-8")
    return path


def test_build_artifact_writes_npz_and_meta(tmp_path):
    qnet, n_rows = _qnet()
    dataset = _write_dataset(tmp_path)

    meta = build_artifact(
        qnet,
        manifest_path=BASIC_MANIFEST,
        dataset_path=dataset,
        config=ExportConfig(),
        output_dir=tmp_path / "artifact",
        n_calibration_rows=n_rows,
    )

    out = tmp_path / "artifact"
    assert (out / "model.npz").is_file()
    assert (out / "meta.json").is_file()
    assert meta["input_size"] == 17
    assert meta["output_size"] == 9
    assert meta["quantization"] == "int8"
    assert meta["target_runtime"] == "tflm"
    assert meta["n_calibration_rows"] == n_rows
    for key in ("manifest_hash", "dataset_hash"):
        assert len(meta[key]) == 64
        int(meta[key], 16)


def test_meta_hashes_match_input_files(tmp_path):
    qnet, n_rows = _qnet()
    dataset = _write_dataset(tmp_path)

    meta = build_artifact(
        qnet,
        manifest_path=BASIC_MANIFEST,
        dataset_path=dataset,
        config=ExportConfig(),
        output_dir=tmp_path / "artifact",
        n_calibration_rows=n_rows,
    )

    assert meta["manifest_hash"] == sha256_file(BASIC_MANIFEST)
    assert (
        meta["manifest_hash"] == hashlib.sha256(BASIC_MANIFEST.read_bytes()).hexdigest()
    )
    assert meta["dataset_hash"] == hashlib.sha256(dataset.read_bytes()).hexdigest()


def test_model_npz_key_scheme_and_dtypes(tmp_path):
    qnet, n_rows = _qnet()
    dataset = _write_dataset(tmp_path)
    build_artifact(
        qnet,
        manifest_path=BASIC_MANIFEST,
        dataset_path=dataset,
        config=ExportConfig(),
        output_dir=tmp_path / "artifact",
        n_calibration_rows=n_rows,
    )

    with np.load(tmp_path / "artifact" / "model.npz") as npz:
        keys = set(npz.files)
        assert keys == {
            "W0_q",
            "W0_s",
            "b0",
            "W1_q",
            "W1_s",
            "b1",
            "Wa_q",
            "Wa_s",
            "ba",
            "Ws_q",
            "Ws_s",
            "bs",
            "spec_input_scale",
            "spec_input_zero_point",
            "spec_hidden_0_scale",
            "spec_hidden_0_zero_point",
            "spec_hidden_1_scale",
            "spec_hidden_1_zero_point",
            "spec_head_action_scale",
            "spec_head_action_zero_point",
            "spec_head_scalar_scale",
            "spec_head_scalar_zero_point",
        }
        assert npz["W0_q"].dtype == np.int8
        assert npz["W0_s"].dtype == np.float64
        assert npz["b0"].dtype == np.float64
        assert npz["Wa_q"].shape == (32, 7)
        assert npz["Ws_s"].shape == (2,)


def test_build_artifact_is_byte_deterministic(tmp_path):
    qnet, n_rows = _qnet()
    dataset = _write_dataset(tmp_path)
    kwargs = dict(
        manifest_path=BASIC_MANIFEST,
        dataset_path=dataset,
        config=ExportConfig(),
        n_calibration_rows=n_rows,
    )

    build_artifact(qnet, output_dir=tmp_path / "a", **kwargs)
    build_artifact(qnet, output_dir=tmp_path / "b", **kwargs)

    for name in ("model.npz", "meta.json"):
        assert (tmp_path / "a" / name).read_bytes() == (
            tmp_path / "b" / name
        ).read_bytes(), name


def test_load_artifact_round_trip(tmp_path):
    qnet, n_rows = _qnet()
    dataset = _write_dataset(tmp_path)
    build_artifact(
        qnet,
        manifest_path=BASIC_MANIFEST,
        dataset_path=dataset,
        config=ExportConfig(),
        output_dir=tmp_path / "artifact",
        n_calibration_rows=n_rows,
    )

    loaded = load_artifact(tmp_path / "artifact")

    assert loaded.meta["input_size"] == 17
    assert loaded.qnet.config == qnet.config
    for key in qnet.weight_q:
        assert np.array_equal(loaded.qnet.weight_q[key], qnet.weight_q[key])
        assert np.array_equal(loaded.qnet.weight_scales[key], qnet.weight_scales[key])
    X = np.random.default_rng(11).uniform(0.0, 1.0, size=(8, 17))
    pa_a, ps_a = loaded.qnet.predict(X)
    pa_b, ps_b = qnet.predict(X)
    assert np.array_equal(pa_a, pa_b)
    assert np.array_equal(ps_a, ps_b)


def test_load_artifact_missing_dir_raises(tmp_path):
    with pytest.raises(OSError):
        load_artifact(tmp_path / "nope")


def _rewrite_npz(path: Path, mutate) -> None:
    with np.load(path) as npz:
        arrays = {key: npz[key] for key in npz.files}
    mutate(arrays)
    np.savez(path, **{key: arrays[key] for key in sorted(arrays)})


def test_load_artifact_rejects_missing_weight_code(tmp_path):
    qnet, n_rows = _qnet()
    dataset = _write_dataset(tmp_path)
    build_artifact(
        qnet,
        manifest_path=BASIC_MANIFEST,
        dataset_path=dataset,
        config=ExportConfig(),
        output_dir=tmp_path / "artifact",
        n_calibration_rows=n_rows,
    )
    _rewrite_npz(tmp_path / "artifact" / "model.npz", lambda a: a.pop("W1_q"))

    with pytest.raises(ValueError):
        load_artifact(tmp_path / "artifact")


def test_load_artifact_rejects_missing_zero_point(tmp_path):
    qnet, n_rows = _qnet()
    dataset = _write_dataset(tmp_path)
    build_artifact(
        qnet,
        manifest_path=BASIC_MANIFEST,
        dataset_path=dataset,
        config=ExportConfig(),
        output_dir=tmp_path / "artifact",
        n_calibration_rows=n_rows,
    )
    _rewrite_npz(
        tmp_path / "artifact" / "model.npz",
        lambda a: a.pop("spec_input_zero_point"),
    )

    with pytest.raises(ValueError, match="spec_input_zero_point"):
        load_artifact(tmp_path / "artifact")
