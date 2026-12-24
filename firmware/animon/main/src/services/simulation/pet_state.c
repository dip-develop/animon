// SPDX-License-Identifier: Apache-2.0

#include "pet_state.h"

/// TODO: implement simulation stepping identical to animon_core
/// (see ARCHITECTURE.md golden-vector protocol).
esp_err_t pet_state_init(pet_state_t *state, const uint8_t *genome, size_t gene_count) {
    (void)state;
    (void)genome;
    (void)gene_count;
    return ESP_OK;
}

esp_err_t pet_state_tick(pet_state_t *state, uint32_t elapsed_seconds) {
    (void)state;
    (void)elapsed_seconds;
    return ESP_OK;
}