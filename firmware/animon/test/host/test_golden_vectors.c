// SPDX-License-Identifier: Apache-2.0

/// Host test placeholder: golden-vector replay protocol (no real tests yet).
///
/// Protocol (see ARCHITECTURE.md "Dart<->C golden-vector sync protocol"):
///   1. Dart `animon_core` generates examples/test_vectors/<seed>.yaml via
///      `dart run animon_tools:golden_test` whenever simulation numerics
///      change; vectors are append-only per seed and never hand-edited.
///   2. Each vector file carries a header (source_commit, manifest_hash,
///      epsilon) plus a list of steps with inputs and expected_outputs.
///   3. This host test replays every step through the C simulation
///      (main/src/services/simulation/pet_state.c compiled against an
///      esp_err stub) and fails on any deviation beyond `epsilon`.
///   4. Regenerated vectors are committed together with the Dart change; the
///      firmware CI runs this suite on every pull request touching
///      services/simulation/.

#include <stdio.h>

int main(void) {
    // TODO: locate examples/test_vectors/*.yaml, parse header + steps and
    // replay them through pet_state_step/pet_state_init.
    printf("golden-vector host tests: not implemented yet (see file header)\n");
    return 0;
}