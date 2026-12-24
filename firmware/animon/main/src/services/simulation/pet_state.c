// SPDX-License-Identifier: Apache-2.0

/// C mirror of animon_core's PetState + Simulator.step. Operation order and
/// associativity follow packages/animon_core/lib/src/simulation/simulator.dart
/// line for line so double arithmetic matches bit-for-bit; the golden-vector
/// host tests (test/host/) are the acceptance gate. Intentional deviations:
///   - Dart's `%` on ageDays*24 is Euclidean modulo; age_days is clamped
///     non-negative, so C fmod() is equivalent here.
///   - Dart passes events as Set<SimEvent>; C uses a bitmask (see header).

#include <math.h>
#include <stdbool.h>
#include <string.h>

#include "esp_err.h"
#include "services/simulation/pet_state.h"

/// Same double value as Dart's math.pi and glibc M_PI; spelled out so the
/// constant does not depend on <math.h> feature macros.
#define PET_PI 3.141592653589793

/// animon_core PetState._clamp: low bound checked first, high second.
static double pet_clamp(double v, double lo, double hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

static double pet_clamp01(double v) { return pet_clamp(v, 0.0, 1.0); }

esp_err_t pet_state_init(pet_state_t *state, const double *genome_genes,
                         size_t gene_count) {
    if (state == NULL || genome_genes == NULL) {
        return ESP_ERR_INVALID_ARG;
    }
    if (gene_count != PET_GENOME_GENE_COUNT) {
        return ESP_ERR_INVALID_SIZE;
    }
    memset(state, 0, sizeof(*state));
    memcpy(state->genome, genome_genes, sizeof(state->genome));
    // animon_core PetState constructor defaults.
    state->hunger = 0.5;
    state->energy = 0.8;
    state->health = 1.0;
    state->hygiene = 0.8;
    state->happiness = 0.5;
    state->stress = 0.2;
    state->discipline = 0.5;
    state->trust = 0.5;
    return ESP_OK;
}

esp_err_t pet_state_clone(pet_state_t *dst, const pet_state_t *src) {
    if (dst == NULL || src == NULL) {
        return ESP_ERR_INVALID_ARG;
    }
    *dst = *src;
    return ESP_OK;
}

/// animon_core Simulator.applyEvent: events first, each effect clamped as
/// applied (Dart re-clamps inside copyWith); any non-noop event resets
/// time_since_interaction. A bare PET_EVENT_NOOP bit changes nothing.
static void pet_state_apply_events(pet_state_t *state,
                                   const sim_config_t *config,
                                   uint32_t events) {
    if (events == 0) {
        return;
    }
    if (events & PET_EVENT_MASK(PET_EVENT_FEED)) {
        state->hunger = pet_clamp01(state->hunger + config->feed_hunger_delta);
    }
    if (events & PET_EVENT_MASK(PET_EVENT_PLAY)) {
        state->happiness =
            pet_clamp01(state->happiness + config->stimuli_play);
    }
    if (events & PET_EVENT_MASK(PET_EVENT_CLEAN)) {
        state->hygiene =
            pet_clamp01(state->hygiene + config->clean_hygiene_delta);
    }
    if (events & PET_EVENT_MASK(PET_EVENT_PET)) {
        state->happiness =
            pet_clamp01(state->happiness + config->stimuli_petting);
    }
    if (events & PET_EVENT_INTERACTING_MASK) {
        state->time_since_interaction = 0.0;
    }
}

esp_err_t pet_state_step(pet_state_t *state, double delta_seconds,
                         const sim_config_t *config, uint32_t events) {
    if (state == NULL || config == NULL) {
        return ESP_ERR_INVALID_ARG;
    }
    if (config->metabolism_gene_index < 0 ||
        config->metabolism_gene_index >= PET_GENOME_GENE_COUNT) {
        return ESP_ERR_INVALID_ARG;
    }

    pet_state_apply_events(state, config, events);

    // Everything below reads post-event values, exactly like Dart's step()
    // which computes all deltas from `next` before the final copyWith.
    const double hours = delta_seconds / 3600.0;
    const double metabolism = state->genome[config->metabolism_gene_index];
    const double hunger_rate =
        config->hunger_base * (1.0 + metabolism * config->metabolism_strength);
    const double energy_rate = config->energy_regen_base *
                               (1.0 - config->awake_penalty_stress * state->stress);
    const bool health_drained =
        state->hunger > config->health_hunger_threshold ||
        state->hygiene < config->health_hygiene_threshold;

    const double gap = 0.5 - state->happiness;
    const double max_drift = config->happiness_neutral_rate * hours;
    const double drift =
        fabs(gap) <= max_drift ? gap : (gap > 0.0 ? max_drift : -max_drift);
    const double neglect = state->time_since_interaction >= 1.0
                               ? config->neglect_penalty * hours
                               : 0.0;

    // Local hour of day advances with the pet's age (midnight at birth), so
    // circadian phase is a pure function of state — replayable without a wall
    // clock. Firmware maps RTC time onto this same convention.
    const double age_days = state->age_days + delta_seconds / 86400.0;
    const double hour_of_day = fmod(age_days * 24.0, 24.0);

    state->age_days = age_days < 0.0 ? 0.0 : age_days;
    state->hunger = pet_clamp01(state->hunger + hunger_rate * hours);
    state->energy = pet_clamp01(state->energy + energy_rate * hours);
    state->hygiene = pet_clamp01(state->hygiene - config->hygiene_decay_base * hours);
    if (health_drained) {
        state->health =
            pet_clamp01(state->health - config->health_drain_rate * hours);
    }
    state->stress = pet_clamp01(state->stress - config->stress_relax_base * hours);
    // Dart evaluates next.happiness + drift + neglect left-associatively.
    state->happiness = pet_clamp01((state->happiness + drift) + neglect);
    state->time_since_interaction =
        pet_clamp01(state->time_since_interaction + hours / config->full_scale_hours);
    const double angle =
        2.0 * PET_PI * (hour_of_day - config->phase_shift_hours) / 24.0;
    state->circadian_offset = pet_clamp(sin(angle), -1.0, 1.0);
    return ESP_OK;
}

esp_err_t pet_state_catch_up(pet_state_t *state, double total_seconds,
                             const sim_config_t *config) {
    if (state == NULL || config == NULL) {
        return ESP_ERR_INVALID_ARG;
    }
    if (config->timestep_seconds <= 0.0) {
        return ESP_ERR_INVALID_ARG;
    }
    double steps = floor(total_seconds / config->timestep_seconds);
    if (steps > config->max_steps_per_boot) {
        steps = config->max_steps_per_boot;
    }
    for (double i = 0.0; i < steps; i++) {
        esp_err_t err =
            pet_state_step(state, config->timestep_seconds, config, 0);
        if (err != ESP_OK) {
            return err;
        }
    }
    return ESP_OK;
}

esp_err_t pet_state_input_vector(const pet_state_t *state, int lifespan_days,
                                 double out[PET_INPUT_COUNT]) {
    if (state == NULL || out == NULL) {
        return ESP_ERR_INVALID_ARG;
    }
    if (lifespan_days <= 0) {
        return ESP_ERR_INVALID_ARG;
    }
    for (int i = 0; i < PET_GENOME_GENE_COUNT; i++) {
        out[i] = state->genome[i];
    }
    // animon_core toInputVector: only age is normalized here (age/lifespan,
    // clamped); every other field is already stored normalized.
    out[PET_IN_AGE] = pet_clamp01(state->age_days / (double)lifespan_days);
    out[PET_IN_HUNGER] = pet_clamp01(state->hunger);
    out[PET_IN_ENERGY] = pet_clamp01(state->energy);
    out[PET_IN_HEALTH] = pet_clamp01(state->health);
    out[PET_IN_HYGIENE] = pet_clamp01(state->hygiene);
    out[PET_IN_HAPPINESS] = pet_clamp01(state->happiness);
    out[PET_IN_STRESS] = pet_clamp01(state->stress);
    out[PET_IN_DISCIPLINE] = pet_clamp01(state->discipline);
    out[PET_IN_TRUST] = pet_clamp01(state->trust);
    out[PET_IN_TIME_SINCE_INTERACTION] =
        pet_clamp01(state->time_since_interaction);
    out[PET_IN_CIRCADIAN_OFFSET] = state->circadian_offset;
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