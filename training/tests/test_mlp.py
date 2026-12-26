# SPDX-License-Identifier: Apache-2.0
"""Tests for the pure-numpy MLP: forward stability, analytic gradients, training."""

from pathlib import Path

import numpy as np
import yaml

from animon_training.models.mlp import MLP, MLPConfig

REPO_ROOT = Path(__file__).resolve().parents[2]
BASIC_MANIFEST = REPO_ROOT / "examples" / "manifests" / "basic.yaml"


def _random_batch(
    rng: np.random.Generator, n: int, input_size: int, action_size: int = 7
):
    X = rng.uniform(0.0, 1.0, size=(n, input_size))
    y_actions = np.zeros((n, action_size), dtype=np.float64)
    y_actions[np.arange(n), rng.integers(0, action_size, size=n)] = 1.0
    y_scalars = rng.uniform(0.0, 1.0, size=(n, 2))
    return X, y_actions, y_scalars


def test_loss_finite_and_positive():
    rng = np.random.default_rng(0)
    net = MLP(rng=rng)
    X, ya, ys = _random_batch(rng, 32, 17)
    loss = net.loss(X, ya, ys)
    assert np.isfinite(loss)
    assert loss > 0.0


def test_predict_outputs_well_formed():
    rng = np.random.default_rng(1)
    net = MLP(rng=rng)
    X, _, _ = _random_batch(rng, 16, 17)
    p_actions, p_scalars = net.predict(X)
    assert p_actions.shape == (16, 7)
    assert p_scalars.shape == (16, 2)
    np.testing.assert_allclose(p_actions.sum(axis=1), 1.0, atol=1e-12)
    assert np.all((p_scalars >= 0.0) & (p_scalars <= 1.0))


def test_softmax_stable_with_large_logits():
    rng = np.random.default_rng(2)
    net = MLP(rng=rng)
    X = rng.uniform(-1.0, 1.0, size=(8, 17)) * 1.0e4
    p_actions, p_scalars = net.predict(X)
    assert np.all(np.isfinite(p_actions))
    assert np.all(np.isfinite(p_scalars))
    np.testing.assert_allclose(p_actions.sum(axis=1), 1.0, atol=1e-12)


def _tiny_net_and_data():
    """Tiny net + batch whose ReLU pre-activations stay away from the kink.

    Central differences are invalid across a ReLU kink (a sample with all-zero
    activations makes perturbing a bias flip units on/off), so redraw until no
    pre-activation is near zero. Deterministic: fixed seed sequence.
    """
    for seed in range(200):
        data_rng = np.random.default_rng(seed)
        cfg = MLPConfig(
            input_size=4, hidden_layers=(3, 3), action_size=5, scalar_size=2
        )
        net = MLP(cfg, rng=np.random.default_rng(10_000 + seed))
        X = data_rng.uniform(-1.0, 1.0, size=(6, 4))
        ya = np.zeros((6, 5), dtype=np.float64)
        ya[np.arange(6), data_rng.integers(0, 5, size=6)] = 1.0
        ys = data_rng.uniform(0.0, 1.0, size=(6, 2))
        _, pres, _, _ = net._forward(X)
        if all(np.abs(z).min() > 1e-3 for z in pres):
            return net, X, ya, ys
    raise AssertionError("no kink-free configuration found")


def test_analytic_gradients_match_finite_differences():
    net, X, ya, ys = _tiny_net_and_data()

    _, grads = net.loss_and_grads(X, ya, ys, scalar_weight=1.0)

    eps = 1e-6

    def numeric(key: str, idx: tuple[int, ...]) -> float:
        val = net.params[key]
        orig = val[idx]
        val[idx] = orig + eps
        lp = net.loss(X, ya, ys)
        val[idx] = orig - eps
        lm = net.loss(X, ya, ys)
        val[idx] = orig
        return (lp - lm) / (2.0 * eps)

    for key, val in net.params.items():
        numeric_grads = np.empty_like(val)
        it = np.nditer(val, flags=["multi_index"])
        while not it.finished:
            idx = it.multi_index
            numeric_grads[idx] = numeric(key, idx)
            it.iternext()
        np.testing.assert_allclose(
            grads[key],
            numeric_grads,
            atol=1e-5,
            rtol=1e-3,
            err_msg=f"gradient mismatch for {key}",
        )


def test_one_sgd_step_reduces_loss_on_overfittable_batch():
    rng = np.random.default_rng(4)
    cfg = MLPConfig(input_size=6, hidden_layers=(8,), action_size=3, scalar_size=2)
    net = MLP(cfg, rng=np.random.default_rng(20))
    X, ya, ys = _random_batch(rng, 8, 6, action_size=3)

    first = net.loss(X, ya, ys)
    for _ in range(500):
        _, grads = net.loss_and_grads(X, ya, ys)
        for key in net.params:
            net.params[key] -= 0.3 * grads[key]
    last = net.loss(X, ya, ys)

    assert last < first
    assert last < 0.8 * first


def test_determinism_same_seed():
    def run(seed: int):
        net = MLP(rng=np.random.default_rng(seed))
        rng = np.random.default_rng(99)
        X, ya, ys = _random_batch(rng, 16, 17)
        losses = []
        for _ in range(5):
            loss, grads = net.loss_and_grads(X, ya, ys)
            losses.append(loss)
            for key in net.params:
                net.params[key] -= 0.05 * grads[key]
        return {k: v.copy() for k, v in net.params.items()}, losses

    params_a, losses_a = run(42)
    params_b, losses_b = run(42)
    assert all(np.array_equal(params_a[k], params_b[k]) for k in params_a)
    assert losses_a == losses_b


def test_determinism_different_seeds_diverge():
    net_a = MLP(rng=np.random.default_rng(1))
    net_b = MLP(rng=np.random.default_rng(2))
    assert any(
        not np.array_equal(net_a.params[k], net_b.params[k]) for k in net_a.params
    )


def test_config_from_basic_manifest():
    cfg = MLPConfig.from_manifest(BASIC_MANIFEST)
    assert cfg.input_size == 17
    assert cfg.hidden_layers == (32, 32)
    assert cfg.action_size == 7
    assert cfg.scalar_size == 2

    net = MLP(cfg, rng=np.random.default_rng(5))
    assert net.params["W0"].shape == (17, 32)
    assert net.params["Wa"].shape == (32, 7)
    assert net.params["Ws"].shape == (32, 2)


def test_config_defaults_when_manifest_has_no_model_block(tmp_path):
    manifest = tmp_path / "minimal.yaml"
    manifest.write_text(yaml.safe_dump({"schema_version": "1.0.0"}), encoding="utf-8")
    cfg = MLPConfig.from_manifest(manifest)
    assert cfg == MLPConfig()


def test_config_rejects_non_mlp_architecture(tmp_path):
    manifest = tmp_path / "cnn.yaml"
    manifest.write_text(
        yaml.safe_dump({"model": {"architecture": "cnn"}}), encoding="utf-8"
    )
    try:
        MLPConfig.from_manifest(manifest)
    except ValueError as exc:
        assert "mlp" in str(exc)
    else:
        raise AssertionError("expected ValueError for non-mlp architecture")
