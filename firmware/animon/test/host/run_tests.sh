#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Host tests for the firmware simulation — plain gcc, no ESP-IDF needed.
# Compiles services/simulation against a stub esp_err.h and replays the
# Dart-generated golden vectors (examples/test_vectors/seed_*.txt).
#
# -ffp-contract=off is required: it forbids FMA contraction so the C double
# arithmetic stays bit-identical to Dart's (see pet_state.h precision note).

set -euo pipefail
cd "$(dirname "$0")"

REPO_ROOT="$(cd ../../../.. && pwd)"
BUILD_DIR="build"
mkdir -p "$BUILD_DIR"

gcc -std=c11 -O2 -ffp-contract=off -Wall -Wextra -Werror \
    -I stub -I ../../main/src \
    test_golden_vectors.c \
    ../../main/src/services/simulation/pet_state.c \
    ../../main/src/services/simulation/sim_config.c \
    -lm -o "$BUILD_DIR/test_golden_vectors"

"$BUILD_DIR/test_golden_vectors" \
    "$REPO_ROOT"/examples/test_vectors/seed_0001.txt \
    "$REPO_ROOT"/examples/test_vectors/seed_0002.txt