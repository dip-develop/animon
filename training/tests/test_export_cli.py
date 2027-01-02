# SPDX-License-Identifier: Apache-2.0
"""End-to-end tests for the ``animon-export`` CLI (in-process, no subprocesses)."""

import json
from pathlib import Path

import numpy as np
import pytest
import yaml

from animon_training.data.loader import load_dataset
from animon_training.export import cli as export_cli
from animon_training.export.cli import main
from animon_training.export.artifact import load_artifact
from animon_training.models.mlp import MLPConfig
from animon_training.train import train_model

REPO_ROOT = Path(__file__).resolve().parents[2]
BASIC_MANIFEST = REPO_ROOT / "examples" / "manifests" / "basic.yaml"


def _write_synthetic_dataset(path: Path, n_rows: int, seed: int = 7) -> None:
    """Loader-valid JSONL rows: x0..x15 in [0, 1], x16 in [-1, 1], y sums to 1."""
    rng = np.random.default_rng(seed)
    lines = []
    for _ in range(n_rows):
        row = {f"x{i}": float(rng.uniform(0.0, 1.0)) for i in range(16)}
        row["x16"] = float(rng.uniform(-1.0, 1.0))
        actions = np.zeros(7)
        actions[rng.integers(0, 7)] = 1.0
        row.update({f"y{i}": float(actions[i]) for i in range(7)})
        row["y7"] = float(rng.uniform(0.0, 1.0))
        row["y8"] = float(rng.uniform(0.0, 1.0))
        lines.append(json.dumps(row))
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


@pytest.fixture()
def trained_checkpoint(tmp_path):
    """A real train_model run on a synthetic dataset, saved as an .npz checkpoint."""
    dataset = tmp_path / "dataset.jsonl"
    _write_synthetic_dataset(dataset, n_rows=128)
    data = load_dataset(dataset, manifest_path=BASIC_MANIFEST)
    result = train_model(
        data, MLPConfig.from_manifest(BASIC_MANIFEST), epochs=1, seed=0
    )
    checkpoint = tmp_path / "checkpoint.npz"
    np.savez(checkpoint, **result.model.params)
    return dataset, checkpoint


def test_end_to_end_exports_artifact(tmp_path, trained_checkpoint, capsys):
    dataset, checkpoint = trained_checkpoint
    out_dir = tmp_path / "exports"

    exit_code = main(
        [
            "--manifest",
            str(BASIC_MANIFEST),
            "--dataset",
            str(dataset),
            "--checkpoint",
            str(checkpoint),
            "--output",
            str(out_dir),
        ]
    )

    assert exit_code == 0
    out = capsys.readouterr().out
    assert f"artifact written to: {out_dir}" in out
    assert "calibration rows: 115" in out

    meta = json.loads((out_dir / "meta.json").read_text(encoding="utf-8"))
    assert meta["input_size"] == 17
    assert meta["output_size"] == 9
    assert meta["quantization"] == "int8"
    assert meta["target_runtime"] == "tflm"
    assert (out_dir / "model.npz").is_file()

    loaded = load_artifact(out_dir)
    X = np.random.default_rng(1).uniform(0.0, 1.0, size=(4, 17))
    X[:, 16] = np.linspace(-1.0, 1.0, 4)
    pa, ps = loaded.qnet.predict(X)
    assert pa.shape == (4, 7) and ps.shape == (4, 2)
    assert np.all(np.isfinite(pa)) and np.all(np.isfinite(ps))


def test_verify_flag_prints_report_and_passes(tmp_path, trained_checkpoint, capsys):
    dataset, checkpoint = trained_checkpoint
    out_dir = tmp_path / "exports"

    exit_code = main(
        [
            "--manifest",
            str(BASIC_MANIFEST),
            "--dataset",
            str(dataset),
            "--checkpoint",
            str(checkpoint),
            "--output",
            str(out_dir),
            "--verify",
        ]
    )

    assert exit_code == 0
    out = capsys.readouterr().out
    assert "fidelity report (13 samples)" in out
    assert "gate: PASS" in out
    # The artifact is still written when the gate runs.
    assert (out_dir / "model.npz").is_file()


def test_verify_flag_fails_on_corrupted_scales(tmp_path, trained_checkpoint, capsys):
    """A qnet whose scales are 10x off must trip the gate and exit non-zero."""
    dataset, checkpoint = trained_checkpoint
    out_dir = tmp_path / "exports"

    original_build = export_cli.build_artifact

    def corrupting_build(qnet, **kwargs):
        for key in qnet.weight_scales:
            qnet.weight_scales[key] = qnet.weight_scales[key] * 10.0
        return original_build(qnet, **kwargs)

    export_cli.build_artifact = corrupting_build
    try:
        exit_code = main(
            [
                "--manifest",
                str(BASIC_MANIFEST),
                "--dataset",
                str(dataset),
                "--checkpoint",
                str(checkpoint),
                "--output",
                str(out_dir),
                "--verify",
            ]
        )
    finally:
        export_cli.build_artifact = original_build

    assert exit_code == export_cli.EXIT_FIDELITY_GATE_FAILED
    out = capsys.readouterr().out
    assert "gate: FAIL" in out


def test_too_few_calibration_rows_fails(tmp_path, capsys):
    # 70 rows at the manifest's 0.9 split leave 63 train rows, below the guard.
    dataset = tmp_path / "dataset.jsonl"
    _write_synthetic_dataset(dataset, n_rows=70)
    data = load_dataset(dataset, manifest_path=BASIC_MANIFEST)
    result = train_model(
        data, MLPConfig.from_manifest(BASIC_MANIFEST), epochs=1, seed=0
    )
    checkpoint = tmp_path / "checkpoint.npz"
    np.savez(checkpoint, **result.model.params)

    exit_code = main(
        [
            "--manifest",
            str(BASIC_MANIFEST),
            "--dataset",
            str(dataset),
            "--checkpoint",
            str(checkpoint),
            "--output",
            str(tmp_path / "exports"),
        ]
    )

    assert exit_code == 2
    err = capsys.readouterr().err
    assert "error:" in err
    assert "at least 64 rows" in err


def test_missing_checkpoint_fails_with_message(tmp_path, capsys):
    dataset = tmp_path / "dataset.jsonl"
    _write_synthetic_dataset(dataset, n_rows=128)

    exit_code = main(
        [
            "--manifest",
            str(BASIC_MANIFEST),
            "--dataset",
            str(dataset),
            "--checkpoint",
            str(tmp_path / "nope.npz"),
            "--output",
            str(tmp_path / "exports"),
        ]
    )

    assert exit_code == 2
    err = capsys.readouterr().err
    assert "error:" in err
    assert "nope.npz" in err


def test_checkpoint_with_wrong_shapes_fails(tmp_path, trained_checkpoint, capsys):
    dataset, _ = trained_checkpoint
    bad = tmp_path / "bad.npz"
    np.savez(bad, W0=np.zeros((8, 32)), b0=np.zeros(32))

    exit_code = main(
        [
            "--manifest",
            str(BASIC_MANIFEST),
            "--dataset",
            str(dataset),
            "--checkpoint",
            str(bad),
            "--output",
            str(tmp_path / "exports"),
        ]
    )

    assert exit_code == 2
    err = capsys.readouterr().err
    assert "error:" in err
    assert "missing parameter key(s)" in err


def test_config_file_overrides_export_config(tmp_path, trained_checkpoint, capsys):
    dataset, checkpoint = trained_checkpoint
    config = tmp_path / "export.yaml"
    config.write_text(
        yaml.safe_dump(
            {"calibration_method": "percentile", "calibration_percentile": 99.0}
        ),
        encoding="utf-8",
    )

    exit_code = main(
        [
            "--manifest",
            str(BASIC_MANIFEST),
            "--dataset",
            str(dataset),
            "--checkpoint",
            str(checkpoint),
            "--config",
            str(config),
            "--output",
            str(tmp_path / "exports"),
        ]
    )

    assert exit_code == 0
    meta = json.loads((tmp_path / "exports" / "meta.json").read_text(encoding="utf-8"))
    assert meta["calibration_method"] == "percentile"


def test_default_output_dir_is_anchored_at_repo_root(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)

    assert export_cli.DEFAULT_OUTPUT_DIR == REPO_ROOT / "training" / "exports"
