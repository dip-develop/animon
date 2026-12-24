// SPDX-License-Identifier: Apache-2.0

/// Pet state mirror of animon_core's PetState (genome + dynamic + learned).
///
/// Indices follow examples/manifests/basic.yaml and docs/model_contract.md:
/// 17 normalized inputs, 9 model outputs. The C simulation must stay
/// numerically identical to animon_core; verify against the golden vectors in
/// examples/test_vectors/ (see ARCHITECTURE.md).

#ifndef SERVICES_SIMULATION_PET_STATE_H_
#define SERVICES_SIMULATION_PET_STATE_H_

#include <stddef.h>
#include <stdint.h>

#include "esp_err.h"

#ifdef __cplusplus
extern "C" {
#endif

/// Number of genome genes fixed at birth (manifest `genome.genes`).
#define PET_GENOME_GENE_COUNT 6

/// Model contract sizes (docs/model_contract.md); part of schema major.
#define PET_INPUT_COUNT 17
#define PET_OUTPUT_COUNT 9

/// Input indices, in manifest order. Genome group 0-5, dynamic 6-12,
/// learned 13-16.
typedef enum {
    PET_IN_SPECIES_ID = 0,
    PET_IN_TEMPERAMENT,
    PET_IN_STUBBORNNESS,
    PET_IN_EMPATHY,
    PET_IN_METABOLISM,
    PET_IN_CURIOSITY,
    PET_IN_AGE,
    PET_IN_HUNGER,
    PET_IN_ENERGY,
    PET_IN_HEALTH,
    PET_IN_HYGIENE,
    PET_IN_HAPPINESS,
    PET_IN_STRESS,
    PET_IN_DISCIPLINE,
    PET_IN_TRUST,
    PET_IN_TIME_SINCE_INTERACTION,
    PET_IN_CIRCADIAN_OFFSET,
} pet_input_index_t;

/// Output indices: head A softmax actions 0-6, head B sigmoid scalars 7-8.
typedef enum {
    PET_OUT_FEED = 0,
    PET_OUT_PLAY,
    PET_OUT_SLEEP,
    PET_OUT_CLEAN,
    PET_OUT_DISCIPLINE_CHECK,
    PET_OUT_SOOTHE,
    PET_OUT_IDLE,
    PET_OUT_URGENCY,
    PET_OUT_MOOD_VALENCE,
} pet_output_index_t;

/// Full mutable state of one pet. `inputs` is the normalized vector fed to
/// the model (0..1 except circadian_offset which is -1..1); `outputs` holds
/// the last inference results.
typedef struct {
    float genome[PET_GENOME_GENE_COUNT];  ///< Fixed at birth, identity-normalized.
    float inputs[PET_INPUT_COUNT];        ///< Normalized model input vector.
    float outputs[PET_OUTPUT_COUNT];     ///< Last model output vector.
    uint64_t age_seconds;                ///< Pet age accumulated by state_step.
    uint64_t last_interaction_ms;        ///< Wall clock of the last stimulus.
    uint32_t steps_since_sync;           ///< Steps since last NVS persistence.
} pet_state_t;

/// Creates/initialises a pet state from a genome snapshot (genes already
/// normalized 0..1). Seeds dynamic parameters from manifest defaults.
esp_err_t pet_state_init(pet_state_t *state, const float *genome_genes,
                         size_t gene_count);

/// Advances the state by `delta_seconds` of wall-clock time, applying the
/// manifest decay/evolution rules (hunger, energy, hygiene, health, stress,
/// happiness drift) and refreshing derived inputs (age, time_since_interaction,
/// circadian_offset). Must mirror animon_core exactly.
esp_err_t pet_state_step(pet_state_t *state, float delta_seconds);

/// Serializes the state into a flat byte buffer for NVS persistence
/// (`out` receives up to `out_size` bytes, `out_len` gets the written size).
esp_err_t pet_state_serialize(const pet_state_t *state, uint8_t *out,
                              size_t out_size, size_t *out_len);

/// Rebuilds a state from a buffer produced by pet_state_serialize.
esp_err_t pet_state_deserialize(pet_state_t *state, const uint8_t *data,
                                size_t data_len);

#ifdef __cplusplus
}
#endif

#endif  // SERVICES_SIMULATION_PET_STATE_H_