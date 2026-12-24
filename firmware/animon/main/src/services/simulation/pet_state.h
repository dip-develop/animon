// SPDX-License-Identifier: Apache-2.0

/// Pet state mirror of animon_core's PetState (genome + dynamic + learned).
///
/// Indices follow examples/manifests/basic.yaml and docs/model_contract.md:
/// 17 normalized inputs, 9 model outputs. The C simulation must stay
/// numerically identical to animon_core; verify against the golden vectors in
/// examples/test_vectors/ (see ARCHITECTURE.md).
///
/// Precision: all state fields are `double` so host tests replay Dart-generated
/// vectors bit-for-bit (Dart computes in IEEE-754 double, same as C here).
/// On-target this may switch to float once re-validated vectors exist; the
/// golden-vector host tests are the gate for any such change.

#ifndef SERVICES_SIMULATION_PET_STATE_H_
#define SERVICES_SIMULATION_PET_STATE_H_

#include <stddef.h>
#include <stdint.h>

#include "esp_err.h"
#include "services/simulation/sim_config.h"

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

/// Caregiver stimuli understood by pet_state_step — mirrors animon_core's
/// SimEvent enum (same order). A bitmask stands in for Dart's Set<SimEvent>:
/// duplicates are impossible and the set is POD-copyable. PET_EVENT_NOOP has
/// no effect of its own and does not count as an interaction.
typedef enum {
    PET_EVENT_FEED = 0,
    PET_EVENT_PLAY,
    PET_EVENT_CLEAN,
    PET_EVENT_PET,
    PET_EVENT_NOOP,
} pet_event_t;

#define PET_EVENT_MASK(e) (1u << (e))
#define PET_EVENT_INTERACTING_MASK                                           \
    (PET_EVENT_MASK(PET_EVENT_FEED) | PET_EVENT_MASK(PET_EVENT_PLAY) |       \
     PET_EVENT_MASK(PET_EVENT_CLEAN) | PET_EVENT_MASK(PET_EVENT_PET))

/// Full state of one pet, field-for-field mirroring animon_core's PetState.
/// Normalized parameters stay within [0, 1] (circadian_offset within [-1, 1])
/// and age_days is non-negative: every mutation goes through the clamping in
/// pet_state_step/pet_state_init, exactly like Dart's copyWith.
typedef struct {
    double genome[PET_GENOME_GENE_COUNT]; ///< Fixed at birth, identity-normalized.
    double age_days;                      ///< Raw age; input 6 is age/lifespan clamped.
    double hunger;
    double energy;
    double health;
    double hygiene;
    double happiness;
    double stress;
    double discipline;
    double trust;
    /// Normalized time since the last interaction event, in [0, 1].
    double time_since_interaction;
    /// Sinusoid-normalized circadian phase, range [-1, 1].
    double circadian_offset;
    float outputs[PET_OUTPUT_COUNT]; ///< Last model output vector (inference).
    uint32_t steps_since_sync;       ///< Steps since last NVS persistence.
} pet_state_t;

/// Creates/initialises a pet state from a genome snapshot (genes already
/// normalized 0..1). Dynamic fields get animon_core's PetState defaults
/// (hunger 0.5, energy 0.8, health 1.0, hygiene 0.8, happiness 0.5, stress
/// 0.2, discipline 0.5, trust 0.5, time_since_interaction 0, circadian 0).
esp_err_t pet_state_init(pet_state_t *state, const double *genome_genes,
                         size_t gene_count);

/// Deep-copies `src` into `dst` (the genome array is fixed-size, so a plain
/// struct assignment would do; this exists so callers never copy by value).
esp_err_t pet_state_clone(pet_state_t *dst, const pet_state_t *src);

/// Advances the state by `delta_seconds`, mirroring animon_core's
/// Simulator.step exactly: events first (clamped as applied), then decay
/// rules scaled by delta/3600, then age/clock updates. `events` is a bitmask
/// of pet_event_t; any non-noop bit resets time_since_interaction to 0.
esp_err_t pet_state_step(pet_state_t *state, double delta_seconds,
                         const sim_config_t *config,
                         uint32_t events);

/// Replays `total_seconds` of offline time in fixed `config->timestep_seconds`
/// increments, capped at `config->max_steps_per_boot` steps (excess time is
/// dropped, not compressed) — mirrors Simulator.catchUp.
esp_err_t pet_state_catch_up(pet_state_t *state, double total_seconds,
                             const sim_config_t *config);

/// The 17 normalized model inputs in manifest index order (animon_core's
/// toInputVector): genome 0-5, age/lifespan at 6, dynamic 7-12, learned
/// 13-16. `lifespan_days` is config->lifespan_days.
esp_err_t pet_state_input_vector(const pet_state_t *state, int lifespan_days,
                                 double out[PET_INPUT_COUNT]);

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