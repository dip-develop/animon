// SPDX-License-Identifier: Apache-2.0

/// Host test: replay Dart-generated golden vectors through the C simulation
/// (no ESP-IDF; see run_tests.sh).
///
/// Protocol (ARCHITECTURE.md "Dart<->C golden-vector sync protocol"):
///   1. `dart run animon_tools:golden_test --export <file>` writes a flat
///      machine-readable companion to the canonical YAML vectors
///      (examples/test_vectors/seed_*.txt). Regenerate both together when
///      simulation numerics change; never hand-edit.
///   2. This runner parses each .txt file, replays every step through
///      pet_state_step with the scripted event, and compares all 17 inputs.
///   3. Comparison: C results are rounded to 6 decimals with
///      round-half-away-from-zero (same rule as Dart's num.round()) and must
///      match the recorded value within 5e-7 — i.e. identical at golden
///      precision. Any deviation fails with step/param diagnostics.

#include <math.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "esp_err.h"
#include "services/simulation/pet_state.h"
#include "services/simulation/sim_config.h"

#define LINE_MAX_LEN 1024
#define MAX_REPORTED_ERRORS 20

static const char *kInputNames[PET_INPUT_COUNT] = {
    "species_id",      "temperament",   "stubbornness", "empathy",
    "metabolism",      "curiosity",     "age",          "hunger",
    "energy",          "health",        "hygiene",      "happiness",
    "stress",          "discipline",    "trust",        "time_since_interaction",
    "circadian_offset"};

/// Round to golden precision, half away from zero (matches Dart .round()).
static double round6(double v) { return round(v * 1e6) / 1e6; }

/// Parses `key=value` tokens out of a whitespace-separated line. Returns the
/// value via *out (strtod) or false when the key is absent.
static bool parse_kv(const char *line, const char *key, double *out) {
    size_t key_len = strlen(key);
    const char *p = line;
    while (*p != '\0') {
        while (*p == ' ' || *p == '\t') {
            p++;
        }
        if (strncmp(p, key, key_len) == 0 && p[key_len] == '=') {
            char *end = NULL;
            *out = strtod(p + key_len + 1, &end);
            return end != p + key_len + 1;
        }
        while (*p != '\0' && *p != ' ' && *p != '\t') {
            p++;
        }
    }
    return false;
}

/// Parses a comma-separated numeric list (`key=v0,v1,...`) into out[0..count).
static bool parse_list(const char *line, const char *key, double *out,
                       int count) {
    size_t key_len = strlen(key);
    const char *p = line;
    while (*p != '\0') {
        while (*p == ' ' || *p == '\t') {
            p++;
        }
        if (strncmp(p, key, key_len) == 0 && p[key_len] == '=') {
            const char *v = p + key_len + 1;
            for (int i = 0; i < count; i++) {
                char *end = NULL;
                out[i] = strtod(v, &end);
                if (end == v) {
                    return false;
                }
                v = end;
                if (i + 1 < count) {
                    if (*v != ',') {
                        return false;
                    }
                    v++;
                }
            }
            return true;
        }
        while (*p != '\0' && *p != ' ' && *p != '\t') {
            p++;
        }
    }
    return false;
}

typedef struct {
    int errors;
    int reported;
} error_counter_t;

static void report_mismatch(error_counter_t *errors, const char *file,
                            int step_index, int param, double expected,
                            double computed) {
    errors->errors++;
    if (errors->reported < MAX_REPORTED_ERRORS) {
        errors->reported++;
        fprintf(stderr,
                "%s: step %d: input[%d] (%s) mismatch: expected %.6f, "
                "computed %.6f\n",
                file, step_index, param, kInputNames[param], expected,
                computed);
    }
}

/// Replays one vectors file. Returns 0 when every step matches.
static int replay_file(const char *path) {
    FILE *file = fopen(path, "r");
    if (file == NULL) {
        fprintf(stderr, "%s: cannot open\n", path);
        return 2;
    }

    const sim_config_t config = sim_config_from_basic_manifest();
    error_counter_t errors = {0, 0};
    pet_state_t state;
    double inputs[PET_INPUT_COUNT];
    char line[LINE_MAX_LEN];
    int header_steps = -1;
    int seen_steps = 0;
    bool have_initial = false;

    while (fgets(line, sizeof(line), file) != NULL) {
        if (line[0] == '#' || line[0] == '\n' || line[0] == '\r') {
            continue;
        }
        double value = 0.0;
        if (strncmp(line, "steps=", 6) == 0) {
            parse_kv(line, "steps", &value);
            header_steps = (int)value;
        } else if (strncmp(line, "initial_state", 13) == 0) {
            double genome[PET_GENOME_GENE_COUNT];
            if (!parse_list(line, "genome", genome, PET_GENOME_GENE_COUNT) ||
                !parse_kv(line, "age_days", &value)) {
                fprintf(stderr, "%s: malformed initial_state line\n", path);
                fclose(file);
                return 2;
            }
            if (pet_state_init(&state, genome, PET_GENOME_GENE_COUNT) !=
                ESP_OK) {
                fprintf(stderr, "%s: pet_state_init failed\n", path);
                fclose(file);
                return 2;
            }
            state.age_days = value;
            static const char *kStateKeys[] = {
                "hunger",       "energy",        "health",
                "hygiene",      "happiness",     "stress",
                "discipline",   "trust",         "time_since_interaction",
                "circadian_offset"};
            double *kStateFields[] = {
                &state.hunger,
                &state.energy,
                &state.health,
                &state.hygiene,
                &state.happiness,
                &state.stress,
                &state.discipline,
                &state.trust,
                &state.time_since_interaction,
                &state.circadian_offset};
            for (size_t i = 0; i < sizeof(kStateKeys) / sizeof(kStateKeys[0]);
                 i++) {
                if (!parse_kv(line, kStateKeys[i], kStateFields[i])) {
                    fprintf(stderr, "%s: initial_state missing %s\n", path,
                            kStateKeys[i]);
                    fclose(file);
                    return 2;
                }
            }
            have_initial = true;
        } else if (strncmp(line, "step ", 5) == 0) {
            if (!have_initial) {
                fprintf(stderr, "%s: step before initial_state\n", path);
                fclose(file);
                return 2;
            }
            int index = 0;
            double delta = 0.0;
            double event_id = -1.0;
            if (!parse_kv(line, "index", &value)) {
                fprintf(stderr, "%s: step missing index\n", path);
                fclose(file);
                return 2;
            }
            index = (int)value;
            parse_kv(line, "delta_seconds", &delta);
            parse_kv(line, "event", &event_id);

            double expected[PET_INPUT_COUNT];
            if (!parse_list(line, "inputs", expected, PET_INPUT_COUNT)) {
                fprintf(stderr, "%s: step %d missing inputs\n", path, index);
                fclose(file);
                return 2;
            }

            seen_steps++;
            if (index != seen_steps) {
                fprintf(stderr, "%s: step index %d out of order (expected %d)\n",
                        path, index, seen_steps);
                errors.errors++;
            }

            uint32_t mask = event_id < 0 ? 0 : PET_EVENT_MASK((int)event_id);
            if (pet_state_step(&state, delta, &config, mask) != ESP_OK) {
                fprintf(stderr, "%s: pet_state_step failed at step %d\n", path,
                        index);
                fclose(file);
                return 2;
            }
            if (pet_state_input_vector(&state, config.lifespan_days, inputs) !=
                ESP_OK) {
                fprintf(stderr, "%s: input vector failed at step %d\n", path,
                        index);
                fclose(file);
                return 2;
            }
            for (int i = 0; i < PET_INPUT_COUNT; i++) {
                double got = round6(inputs[i]);
                if (fabs(got - expected[i]) >= 5e-7) {
                    report_mismatch(&errors, path, index, i, expected[i], got);
                }
            }
        }
        // Other header keys (manifest=, seed=, timestep_seconds=) are
        // informational for the C runner; the config mirrors basic.yaml.
    }
    fclose(file);

    if (!have_initial) {
        fprintf(stderr, "%s: no initial_state line\n", path);
        return 2;
    }
    if (header_steps >= 0 && seen_steps != header_steps) {
        fprintf(stderr, "%s: step count %d != header steps %d\n", path,
                seen_steps, header_steps);
        errors.errors++;
    }
    if (errors.reported < errors.errors) {
        fprintf(stderr, "%s: ... %d more mismatches\n", path,
                errors.errors - errors.reported);
    }
    if (errors.errors > 0) {
        fprintf(stderr, "%s: FAIL (%d mismatches)\n", path, errors.errors);
        return 1;
    }
    printf("%s: OK (%d steps)\n", path, seen_steps);
    return 0;
}

int main(int argc, char **argv) {
    if (argc < 2) {
        fprintf(stderr, "usage: %s <vectors.txt>...\n", argv[0]);
        return 2;
    }
    int failures = 0;
    for (int i = 1; i < argc; i++) {
        int result = replay_file(argv[i]);
        if (result != 0) {
            failures++;
        }
    }
    return failures == 0 ? 0 : 1;
}