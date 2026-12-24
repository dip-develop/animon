// SPDX-License-Identifier: Apache-2.0

#include "esp_err.h"

/// Pet state mirror of animon_core's PetState (dynamic + learned inputs).
///
/// TODO: implement fields and tick update matching the Dart simulation;
/// verify against golden vectors in examples/test_vectors/.
typedef struct {
    // TODO: add state fields once the C simulation lands.
    int placeholder;
} pet_state_t;

/// Creates/initialises a pet state from a genome snapshot.
esp_err_t pet_state_init(pet_state_t *state, const uint8_t *genome, size_t gene_count);

/// Advances the state by one simulation timestep.
esp_err_t pet_state_tick(pet_state_t *state, uint32_t elapsed_seconds);