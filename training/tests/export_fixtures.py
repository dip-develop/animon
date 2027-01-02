# SPDX-License-Identifier: Apache-2.0
"""Shared synthetic fixtures for the export tests (issue #18).

The committed tiny sample has only 12 rows and cannot pass the calibration
guard, so export tests build their own seeded dataset with loader-valid ranges:
x0..x15 in [0, 1] and x16 in [-1, 1].
"""

from __future__ import annotations

import numpy as np

from animon_training.data.loader import DatasetArrays
from animon_training.models.mlp import MLP


def synthetic_dataset(n_rows: int = 512, seed: int = 7) -> DatasetArrays:
    """Seeded dataset with loader-valid input ranges and one-hot action labels."""
    rng = np.random.default_rng(seed)
    X = rng.uniform(0.0, 1.0, size=(n_rows, 16))
    X = np.column_stack([X, rng.uniform(-1.0, 1.0, size=n_rows)])
    y_actions = np.zeros((n_rows, 7), dtype=np.float64)
    y_actions[np.arange(n_rows), rng.integers(0, 7, size=n_rows)] = 1.0
    y_scalars = rng.uniform(0.0, 1.0, size=(n_rows, 2))
    return DatasetArrays(X=X, y_actions=y_actions, y_scalars=y_scalars)


def small_weight_mlp(seed: int = 3) -> MLP:
    """Untrained MLP with weights scaled down so QDQ error stays small."""
    net = MLP(rng=np.random.default_rng(seed))
    for key, value in net.params.items():
        if key.startswith("W"):
            net.params[key] = value * 0.3
    return net
