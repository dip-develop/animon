# SPDX-License-Identifier: Apache-2.0
"""``animon-train`` command-line entry point: dataset -> train -> metrics report.

Precedence: CLI flags override the optional ``--config`` YAML file, which
overrides the built-in defaults (epochs=10, batch_size=64, learning_rate=1e-3,
seed=0, scalar_weight=1.0). ``--manifest`` and ``--dataset`` must come from one
of those two sources; there are no implicit path defaults so the CLI never
silently trains on the wrong files.

Metrics are computed on the validation split produced inside the training run
(:func:`animon_training.train.train_model`), not on a re-split, so the reported
numbers match the losses shown in the history.

The ``quantization`` config key is accepted but ignored: INT8/TFLM export is a
separate concern (issue #18). ``--output`` saves the float64 weights as an
``.npz`` checkpoint only -- no quantization happens here.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path
from typing import Any

import numpy as np
import yaml

from .data.loader import load_dataset
from .metrics import evaluate
from .models.mlp import MLPConfig
from .train import train_model

DEFAULTS: dict[str, Any] = {
    "epochs": 10,
    "batch_size": 64,
    "learning_rate": 1e-3,
    "seed": 0,
    "scalar_weight": 1.0,
}


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="animon-train",
        description=(
            "Train the Animon MLP on a JSONL dataset and print an evaluation "
            "report (action accuracy, ECE, Brier) on the validation split."
        ),
    )
    parser.add_argument("--manifest", help="path to the manifest YAML")
    parser.add_argument("--dataset", help="path to the JSONL dataset")
    parser.add_argument(
        "--config",
        help="optional YAML config file with defaults; CLI flags override it",
    )
    parser.add_argument("--epochs", type=int, help="number of training epochs")
    parser.add_argument("--seed", type=int, help="RNG seed for reproducibility")
    parser.add_argument("--batch-size", type=int, dest="batch_size")
    parser.add_argument("--learning-rate", type=float, dest="learning_rate")
    parser.add_argument("--scalar-weight", type=float, dest="scalar_weight")
    parser.add_argument(
        "--output",
        help="optional path to save the trained weights as an .npz checkpoint",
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


def _resolve(cli_value: Any, config: dict[str, Any], key: str) -> Any:
    if cli_value is not None:
        return cli_value
    value = config.get(key)
    if value is not None:
        return value
    return DEFAULTS.get(key)


def main(argv: list[str] | None = None) -> int:
    args = _build_parser().parse_args(argv)

    try:
        config: dict[str, Any] = {}
        if args.config is not None:
            config = _load_config(args.config)
        if "quantization" in config:
            print(
                "note: 'quantization' config key ignored; INT8 export is not "
                "implemented yet (issue #18)",
                file=sys.stderr,
            )

        manifest = args.manifest or config.get("manifest")
        dataset = args.dataset or config.get("dataset")
        if manifest is None or dataset is None:
            missing = [
                name
                for name, value in (("--manifest", manifest), ("--dataset", dataset))
                if value is None
            ]
            raise ValueError(
                f"missing required option(s): {', '.join(missing)}; pass them as "
                "flags or provide them via --config"
            )

        epochs = _resolve(args.epochs, config, "epochs")
        batch_size = _resolve(args.batch_size, config, "batch_size")
        learning_rate = _resolve(args.learning_rate, config, "learning_rate")
        seed = _resolve(args.seed, config, "seed")
        scalar_weight = _resolve(args.scalar_weight, config, "scalar_weight")

        data = load_dataset(dataset, manifest_path=manifest)
        model_config = MLPConfig.from_manifest(manifest)
        result = train_model(
            data,
            model_config,
            epochs=int(epochs),
            batch_size=int(batch_size),
            learning_rate=float(learning_rate),
            seed=int(seed),
            scalar_weight=float(scalar_weight),
            manifest_path=manifest,
        )
        report = evaluate(result.model, result.val)

        n_train = result.train.X.shape[0]
        n_val = result.val.X.shape[0]
        history = result.history
        print(f"dataset rows: {data.X.shape[0]}")
        print(f"train rows: {n_train}, val rows: {n_val}")
        print(f"epochs: {history.epochs}")
        print(f"final train loss: {history.train_losses[-1]:.6f}")
        print(f"final val loss: {history.val_losses[-1]:.6f}")
        print(f"action accuracy: {report.action_accuracy:.4f}")
        print(f"ece: {report.ece:.4f}")
        print(f"brier: {report.brier:.4f}")

        output = args.output or config.get("output")
        if output is not None:
            np.savez(Path(output), **result.model.params)
            print(f"weights saved to: {output}")
        return 0
    except (OSError, ValueError, yaml.YAMLError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
