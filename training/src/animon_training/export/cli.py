# SPDX-License-Identifier: Apache-2.0
"""``animon-export`` command-line entry point: checkpoint -> INT8 artifact.

Consumes the float64 ``.npz`` checkpoints written by ``animon-train --output``
(decision D-F) and emits a numpy-native INT8 artifact directory (decision D-A):
``model.npz`` + ``meta.json`` per :mod:`animon_training.export.artifact`. The
real ``.tflite`` flatbuffer is deferred to a follow-up paired with the firmware
loader choice (issue #15).

Precedence for ExportConfig: CLI has no quantization flags, so the optional
``--config`` YAML overrides the manifest-derived config field by field; unknown
keys are ignored like :meth:`ExportConfig.from_dict`.

Calibration reuses the training split logic (:mod:`animon_training.data.split`)
with a fixed seed, so the same dataset always calibrates on the same rows and
the export is fully reproducible.

``--verify`` runs the fidelity gate (:mod:`animon_training.export.verify`) on the
validation side of that same split -- rows the calibration never saw -- prints
the report and exits 3 when a tolerance is missed. It is opt-in because the gate
needs the dataset's held-out rows and callers exporting from a pipeline may want
to run it separately; exit code 2 stays reserved for input/usage errors.
"""

from __future__ import annotations

import argparse
import dataclasses
import sys
from pathlib import Path
from typing import Any

import numpy as np
import yaml

from ..data.loader import load_dataset
from ..data.split import slice_dataset, split_indices, train_fraction_from_manifest
from ..models.mlp import MLP, MLPConfig
from .artifact import META_FILE, MODEL_FILE, build_artifact
from .calibrate import calibrate
from .config import ExportConfig
from .contract import validate_params
from .quantization import QuantizedMLP
from .verify import fidelity_report

# Fixed split seed: export must be reproducible without a --seed flag; the
# rows need not match the training run's split, only the same train-split logic.
EXPORT_SPLIT_SEED = 0

# Distinct from the exit code 2 used for input/usage errors: the artifact was
# written, but it failed the fidelity gate.
EXIT_FIDELITY_GATE_FAILED = 3

# Anchored to the repository root so the default lands in the gitignored
# (decision D-G) directory regardless of the caller's working directory.
DEFAULT_OUTPUT_DIR = Path(__file__).resolve().parents[4] / "training" / "exports"


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="animon-export",
        description=(
            "Export a trained float64 checkpoint as an INT8 artifact directory "
            "(model.npz + meta.json), calibrated on the dataset's training split."
        ),
    )
    parser.add_argument("--manifest", help="path to the manifest YAML")
    parser.add_argument(
        "--dataset", help="path to the JSONL dataset (for calibration and dataset_hash)"
    )
    parser.add_argument(
        "--checkpoint",
        help="path to the float64 .npz checkpoint from animon-train --output",
    )
    parser.add_argument(
        "--config",
        help="optional YAML config file with ExportConfig overrides; it overrides the manifest-derived config",
    )
    parser.add_argument(
        "--output",
        help=f"artifact output directory (default: {DEFAULT_OUTPUT_DIR}, relative to the repository root)",
    )
    parser.add_argument(
        "--verify",
        action="store_true",
        help=(
            "run the fidelity gate on the dataset's validation split after emission "
            "and exit 3 when a tolerance is missed"
        ),
    )
    return parser


def _load_config(path: str) -> dict[str, Any]:
    with Path(path).open(encoding="utf-8") as handle:
        config = yaml.safe_load(handle)
    if config is None:
        return {}
    if not isinstance(config, dict):
        raise ValueError(f"config {path}: expected a YAML mapping at the top level")
    return config


def _resolve_export_config(manifest: str, config_path: str | None) -> ExportConfig:
    """Manifest-derived config, overridden field-by-field by --config."""
    fields = dataclasses.asdict(ExportConfig.from_manifest(manifest))
    if config_path is not None:
        overrides = _load_config(config_path)
        known = {
            k: v for k, v in overrides.items() if k in ExportConfig.__annotations__
        }
        fields.update(known)
    return ExportConfig(**fields)


def main(argv: list[str] | None = None) -> int:
    args = _build_parser().parse_args(argv)

    try:
        missing = [
            name
            for name, value in (
                ("--manifest", args.manifest),
                ("--dataset", args.dataset),
                ("--checkpoint", args.checkpoint),
            )
            if value is None
        ]
        if missing:
            raise ValueError(
                f"missing required option(s): {', '.join(missing)}; pass them as flags"
            )

        manifest, dataset, checkpoint = args.manifest, args.dataset, args.checkpoint
        for label, path in (("--manifest", manifest), ("--dataset", dataset)):
            if not Path(path).is_file():
                raise ValueError(f"{label} file not found: {path}")
        if not Path(checkpoint).is_file():
            raise ValueError(f"--checkpoint file not found: {checkpoint}")

        export_config = _resolve_export_config(manifest, args.config)
        model_config = MLPConfig.from_manifest(manifest)

        with np.load(checkpoint) as npz:
            params = validate_params({key: npz[key] for key in npz.files}, model_config)

        model = MLP(model_config)
        model.params = params

        data = load_dataset(dataset, manifest_path=manifest)
        train_fraction = train_fraction_from_manifest(manifest)
        rng = np.random.default_rng(EXPORT_SPLIT_SEED)
        train_idx, val_idx = split_indices(data.X.shape[0], train_fraction, rng)
        train = slice_dataset(data, train_idx)
        val = slice_dataset(data, val_idx)

        calibration = calibrate(model, train, export_config)
        qnet = QuantizedMLP(model, calibration.activation_specs)

        output_dir = Path(args.output) if args.output else DEFAULT_OUTPUT_DIR
        meta = build_artifact(
            qnet,
            manifest_path=manifest,
            dataset_path=dataset,
            config=export_config,
            output_dir=output_dir,
            n_calibration_rows=calibration.n_rows,
        )

        print(f"artifact written to: {output_dir}")
        print(f"  {MODEL_FILE}, {META_FILE}")
        print(f"manifest_hash: {meta['manifest_hash']}")
        print(f"dataset_hash: {meta['dataset_hash']}")
        print(f"calibration rows: {calibration.n_rows}")

        if args.verify:
            report = fidelity_report(model, qnet, val.X)
            for line in report.summary().splitlines():
                print(line)
            if not report.passed:
                return EXIT_FIDELITY_GATE_FAILED
        return 0
    except (OSError, ValueError, TypeError, yaml.YAMLError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
