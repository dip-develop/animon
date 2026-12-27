# SPDX-License-Identifier: Apache-2.0
"""In-process tests for the ``animon-train`` CLI (no subprocesses)."""

from pathlib import Path

import numpy as np
import pytest
import yaml

from animon_training.cli import main
from animon_training.models.mlp import MLP, MLPConfig

REPO_ROOT = Path(__file__).resolve().parents[2]
TINY_SAMPLE = REPO_ROOT / "examples" / "datasets" / "tiny_sample.jsonl"
BASIC_MANIFEST = REPO_ROOT / "examples" / "manifests" / "basic.yaml"


@pytest.fixture()
def base_args():
    return [
        "--manifest",
        str(BASIC_MANIFEST),
        "--dataset",
        str(TINY_SAMPLE),
        "--epochs",
        "2",
        "--seed",
        "0",
    ]


def test_end_to_end_reports_metrics(base_args, capsys):
    exit_code = main(base_args)
    assert exit_code == 0
    out = capsys.readouterr().out
    assert "dataset rows: 12" in out
    assert "epochs: 2" in out
    assert "action accuracy:" in out
    assert "ece:" in out
    assert "brier:" in out


def test_missing_dataset_file_fails_with_message(base_args, capsys):
    base_args[base_args.index(str(TINY_SAMPLE))] = str(
        REPO_ROOT / "examples" / "datasets" / "does_not_exist.jsonl"
    )
    exit_code = main(base_args)
    assert exit_code == 2
    err = capsys.readouterr().err
    assert "error:" in err
    assert "does_not_exist.jsonl" in err


def test_missing_required_options_lists_flags(capsys):
    exit_code = main([])
    assert exit_code == 2
    err = capsys.readouterr().err
    assert "missing required option(s)" in err
    assert "--manifest" in err
    assert "--dataset" in err


def test_malformed_jsonl_fails_with_line_number(tmp_path, capsys):
    bad = tmp_path / "bad.jsonl"
    bad.write_text("not json at all\n", encoding="utf-8")
    exit_code = main(
        [
            "--manifest",
            str(BASIC_MANIFEST),
            "--dataset",
            str(bad),
            "--epochs",
            "1",
        ]
    )
    assert exit_code == 2
    err = capsys.readouterr().err
    assert "error:" in err
    assert "line 1" in err


def test_cli_flag_overrides_config_file(tmp_path, base_args, capsys):
    config = tmp_path / "train.yaml"
    config.write_text(
        yaml.safe_dump(
            {
                "manifest": str(BASIC_MANIFEST),
                "dataset": str(TINY_SAMPLE),
                "epochs": 5,
                "seed": 0,
            }
        ),
        encoding="utf-8",
    )
    # Config alone would train 5 epochs; the CLI flag wins.
    exit_code = main(["--config", str(config), "--epochs", "2"])
    assert exit_code == 0
    out = capsys.readouterr().out
    assert "epochs: 2" in out

    # Without the flag, the config value applies.
    capsys.readouterr()
    exit_code = main(["--config", str(config)])
    assert exit_code == 0
    assert "epochs: 5" in capsys.readouterr().out


def test_output_saves_reloadable_npz(tmp_path, base_args, capsys):
    out_path = tmp_path / "weights.npz"
    base_args[base_args.index("--epochs") + 1] = "1"
    exit_code = main(base_args + ["--output", str(out_path)])
    assert exit_code == 0
    assert f"weights saved to: {out_path}" in capsys.readouterr().out

    loaded = np.load(out_path)
    expected_keys = set(MLP(MLPConfig()).params.keys())
    assert set(loaded.files) == expected_keys
    for key, array in MLP(MLPConfig()).params.items():
        assert loaded[key].shape == array.shape
