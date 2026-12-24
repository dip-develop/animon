# SPDX-License-Identifier: Apache-2.0
"""Smoke test for the training package skeleton."""

import animon_training


def test_package_imports():
    assert animon_training.__version__ == "0.1.0"
