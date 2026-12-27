# SPDX-License-Identifier: Apache-2.0
"""Pure-numpy MLP with dual heads and a combined cross-entropy + BCE loss.

Architecture mirrors the manifest ``model:`` block (see
``examples/manifests/basic.yaml``): an input layer, ReLU hidden layers, then a
softmax head over actions and a sigmoid head over scalars. Everything runs in
float64; no automatic differentiation is used (operator decision D1), so
gradients are hand-derived and checked against finite differences in the tests.

Targets: ``y_actions`` is an [N, action_size] distribution (one-hot for hard
labels) and ``y_scalars`` is an [N, scalar_size] array of values in [0, 1].
"""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

import numpy as np
import yaml

DEFAULT_INPUT_SIZE = 17
DEFAULT_HIDDEN_LAYERS: tuple[int, ...] = (32, 32)
DEFAULT_ACTION_SIZE = 7
DEFAULT_SCALAR_SIZE = 2


@dataclass(frozen=True)
class MLPConfig:
    input_size: int = DEFAULT_INPUT_SIZE
    hidden_layers: tuple[int, ...] = DEFAULT_HIDDEN_LAYERS
    action_size: int = DEFAULT_ACTION_SIZE
    scalar_size: int = DEFAULT_SCALAR_SIZE

    @classmethod
    def from_manifest(cls, manifest_path: str | Path) -> "MLPConfig":
        """Build a config from a manifest's ``model:`` block.

        Falls back to the basic.yaml defaults when the block (or individual
        keys) is absent. Raises ValueError if the architecture is not an mlp
        or a head size is not a positive integer.
        """
        with Path(manifest_path).open(encoding="utf-8") as handle:
            manifest = yaml.safe_load(handle) or {}
        block = manifest.get("model") or {}

        arch = block.get("architecture", "mlp")
        if arch != "mlp":
            raise ValueError(f"unsupported model.architecture {arch!r}, expected 'mlp'")

        input_size = int(block.get("input_size", DEFAULT_INPUT_SIZE))
        hidden = tuple(
            int(size) for size in block.get("hidden_layers", DEFAULT_HIDDEN_LAYERS)
        )

        action_size = DEFAULT_ACTION_SIZE
        scalar_size = DEFAULT_SCALAR_SIZE
        for head in block.get("heads", []):
            size = int(head["size"])
            if size <= 0:
                raise ValueError(f"head size must be positive, got {size}")
            if head.get("type") == "softmax":
                action_size = size
            elif head.get("type") == "sigmoid":
                scalar_size = size

        return cls(
            input_size=input_size,
            hidden_layers=hidden,
            action_size=action_size,
            scalar_size=scalar_size,
        )


def _softmax(logits: np.ndarray) -> np.ndarray:
    shifted = logits - logits.max(axis=1, keepdims=True)
    exp = np.exp(shifted)
    return exp / exp.sum(axis=1, keepdims=True)


def _sigmoid(logits: np.ndarray) -> np.ndarray:
    # The ±500 clip bounds exp() at e^500 ≈ 1.4e217, far below float64 max,
    # so large |logits| in both directions stay finite without overflow.
    return 1.0 / (1.0 + np.exp(-np.clip(logits, -500.0, 500.0)))


class MLP:
    """MLP with explicit float64 parameters and analytic backprop.

    Parameters live in ``self.params`` as a dict keyed by layer name
    (``W0``/``b0``, ..., ``Wa``/``ba`` for the action head, ``Ws``/``bs`` for
    the scalar head); ``gradients`` returns a dict with identical keys and
    shapes so an SGD update is a plain ``p -= lr * g`` loop.

    All randomness comes from the injected ``rng`` (an ``np.random.Generator``).
    When None, one is created unseeded; pass a seeded generator for
    reproducible runs. Weights use He initialization for ReLU layers, biases
    start at zero.
    """

    def __init__(
        self,
        config: MLPConfig | None = None,
        rng: np.random.Generator | None = None,
    ) -> None:
        if not isinstance(rng, (np.random.Generator, type(None))):
            raise TypeError("rng must be a numpy.random.Generator or None")
        self.config = config if config is not None else MLPConfig()
        rng = rng if rng is not None else np.random.default_rng()

        cfg = self.config
        sizes = [cfg.input_size, *cfg.hidden_layers]
        self.params: dict[str, np.ndarray] = {}
        for i, (fan_in, fan_out) in enumerate(zip(sizes[:-1], sizes[1:])):
            self.params[f"W{i}"] = rng.standard_normal((fan_in, fan_out)) * np.sqrt(
                2.0 / fan_in
            )
            self.params[f"b{i}"] = np.zeros(fan_out, dtype=np.float64)

        last = sizes[-1]
        self.params["Wa"] = rng.standard_normal((last, cfg.action_size)) * np.sqrt(
            2.0 / last
        )
        self.params["ba"] = np.zeros(cfg.action_size, dtype=np.float64)
        self.params["Ws"] = rng.standard_normal((last, cfg.scalar_size)) * np.sqrt(
            2.0 / last
        )
        self.params["bs"] = np.zeros(cfg.scalar_size, dtype=np.float64)

    @property
    def n_hidden(self) -> int:
        return len(self.config.hidden_layers)

    def _forward(self, X: np.ndarray):
        """Return (loss-cache activations, action logits, scalar logits)."""
        acts: list[np.ndarray] = [X]
        pres: list[np.ndarray] = []
        h = X
        for i in range(self.n_hidden):
            z = h @ self.params[f"W{i}"] + self.params[f"b{i}"]
            h = np.maximum(z, 0.0)
            pres.append(z)
            acts.append(h)

        za = h @ self.params["Wa"] + self.params["ba"]
        zs = h @ self.params["Ws"] + self.params["bs"]
        return acts, pres, za, zs

    def predict(self, X: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        """Return (action probabilities [N, action_size], scalar probs [N, scalar_size])."""
        _, _, za, zs = self._forward(np.asarray(X, dtype=np.float64))
        return _softmax(za), _sigmoid(zs)

    def loss(
        self,
        X: np.ndarray,
        y_actions: np.ndarray,
        y_scalars: np.ndarray,
        scalar_weight: float = 1.0,
    ) -> float:
        """Combined loss: mean softmax cross-entropy + scalar_weight * mean BCE."""
        return self.loss_and_grads(X, y_actions, y_scalars, scalar_weight)[0]

    def loss_and_grads(
        self,
        X: np.ndarray,
        y_actions: np.ndarray,
        y_scalars: np.ndarray,
        scalar_weight: float = 1.0,
    ) -> tuple[float, dict[str, np.ndarray]]:
        """Compute the combined loss and analytic gradients over every parameter.

        ``y_actions`` holds target distributions [N, action_size] (one-hot for
        hard labels); ``y_scalars`` holds targets in [0, 1]. Both heads are
        averaged over the batch before combining.
        """
        X = np.asarray(X, dtype=np.float64)
        y_actions = np.asarray(y_actions, dtype=np.float64)
        y_scalars = np.asarray(y_scalars, dtype=np.float64)
        n = X.shape[0]

        acts, pres, za, zs = self._forward(X)
        p = _softmax(za)
        s = _sigmoid(zs)

        # Stable CE: logsumexp via the max-shifted exponentials; stable BCE via
        # logaddexp(0, z) - y*z which equals log(1+e^z) - y*z without overflow.
        # Both heads sum over their output dims per sample, then average over
        # the batch, so grads divide by n (rows), not n * head_size.
        shifted = za - za.max(axis=1, keepdims=True)
        lse = za.max(axis=1) + np.log(np.sum(np.exp(shifted), axis=1))
        ce = float(np.mean(lse - np.sum(y_actions * za, axis=1)))
        bce = float(np.mean(np.sum(np.logaddexp(0.0, zs) - y_scalars * zs, axis=1)))
        loss = ce + scalar_weight * bce

        grads: dict[str, np.ndarray] = {
            key: np.zeros_like(val) for key, val in self.params.items()
        }

        dza = (p - y_actions) / n
        dzs = (s - y_scalars) * (scalar_weight / n)

        h_last = acts[-1]
        grads["Wa"] = h_last.T @ dza
        grads["ba"] = dza.sum(axis=0)
        grads["Ws"] = h_last.T @ dzs
        grads["bs"] = dzs.sum(axis=0)

        da = dza @ self.params["Wa"].T + dzs @ self.params["Ws"].T
        for i in reversed(range(self.n_hidden)):
            dz = da * (pres[i] > 0.0)
            grads[f"W{i}"] = acts[i].T @ dz
            grads[f"b{i}"] = dz.sum(axis=0)
            if i > 0:
                da = dz @ self.params[f"W{i}"].T

        return loss, grads
