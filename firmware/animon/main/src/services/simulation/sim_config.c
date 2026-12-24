// SPDX-License-Identifier: Apache-2.0

#include "services/simulation/sim_config.h"

sim_config_t sim_config_from_basic_manifest(void) {
    // Field-by-field mirror of examples/manifests/basic.yaml v1.0.0; the
    // mapping comments in sim_config.h name each manifest path.
    return (sim_config_t){
        .hunger_base = 0.04,
        .metabolism_gene_index = 4,
        .metabolism_strength = 0.5,
        .energy_regen_base = 0.02,
        .awake_penalty_stress = 0.3,
        .hygiene_decay_base = 0.015,
        .health_hunger_threshold = 0.8,
        .health_hygiene_threshold = 0.4,
        .health_drain_rate = 0.02,
        .stress_relax_base = 0.01,
        .happiness_neutral_rate = 0.005,
        .stimuli_play = 0.15,
        .stimuli_petting = 0.1,
        .neglect_penalty = -0.02,
        .feed_hunger_delta = -0.25,
        .clean_hygiene_delta = 0.30,
        .timestep_seconds = 60.0,
        .lifespan_days = 365,
        .max_steps_per_boot = 8640,
        .full_scale_hours = 24.0,
        .phase_shift_hours = 0.0,
    };
}