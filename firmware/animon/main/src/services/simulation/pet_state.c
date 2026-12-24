// SPDX-License-Identifier: Apache-2.0

#include <string.h>

#include "esp_err.h"
#include "services/simulation/pet_state.h"

esp_err_t pet_state_init(pet_state_t *state, const float *genome_genes,
                         size_t gene_count) {
    if (state == NULL || genome_genes == NULL) {
        return ESP_ERR_INVALID_ARG;
    }
    if (gene_count != PET_GENOME_GENE_COUNT) {
        return ESP_ERR_INVALID_SIZE;
    }
    // TODO: copy the genome genes, seed dynamic inputs with manifest defaults
    // (hunger/energy/health/hygiene/happiness/stress start values from
    // examples/manifests/basic.yaml `simulation.decay` baselines) and zero
    // age/interaction bookkeeping. Numerics must match animon_core; verify
    // against examples/test_vectors/ golden vectors.
    memset(state, 0, sizeof(*state));
    memcpy(state->genome, genome_genes, sizeof(state->genome));
    return ESP_OK;
}

esp_err_t pet_state_step(pet_state_t *state, float delta_seconds) {
    if (state == NULL) {
        return ESP_ERR_INVALID_ARG;
    }
    // TODO: implement the per-step update identical to animon_core:
    //   - hunger += hunger_per_hour * dt (metabolism gene modifier),
    //   - energy regen with awake/stress penalty,
    //   - hygiene decay, health drain above hunger/hygiene thresholds,
    //   - stress relax, happiness drift toward neutral plus stimuli,
    //   - age_seconds += dt; refresh derived inputs (age fraction over
    //     lifespan_days, time_since_interaction normalized by
    //     full_scale_hours=24, circadian sinusoid from RTC hour),
    //   - clamp every input to its manifest range.
    // Golden vectors in examples/test_vectors/ are the acceptance test.
    (void)delta_seconds;
    return ESP_OK;
}

esp_err_t pet_state_serialize(const pet_state_t *state, uint8_t *out,
                              size_t out_size, size_t *out_len) {
    if (state == NULL || out == NULL || out_len == NULL) {
        return ESP_ERR_INVALID_ARG;
    }
    // TODO: define a versioned flat layout (magic + schema_version + fixed
    // fields, no pointers) so NVS records survive firmware updates; reject
    // buffers that are too small with ESP_ERR_NO_SPACE.
    (void)out_size;
    *out_len = 0;
    return ESP_ERR_NOT_SUPPORTED;
}

esp_err_t pet_state_deserialize(pet_state_t *state, const uint8_t *data,
                                size_t data_len) {
    if (state == NULL || data == NULL) {
        return ESP_ERR_INVALID_ARG;
    }
    // TODO: inverse of pet_state_serialize; on checksum/schema mismatch fall
    // back to a fresh pet_state_init so a bad record never bricks boot.
    (void)data_len;
    return ESP_ERR_NOT_SUPPORTED;
}