// SPDX-License-Identifier: Apache-2.0

/// Typed simulation coefficients mirroring animon_core's DecayParams plus the
/// manifest blocks the Simulator reads outside `simulation.decay`.
///
/// Every field maps to a path in examples/manifests/basic.yaml (see
/// sim_config_from_basic_manifest for the full mapping). The C numerics must
/// stay identical to animon_core; golden vectors in examples/test_vectors/
/// are the sync contract (ARCHITECTURE.md).

#ifndef SERVICES_SIMULATION_SIM_CONFIG_H_
#define SERVICES_SIMULATION_SIM_CONFIG_H_

#ifdef __cplusplus
extern "C" {
#endif

/// All coefficients pet_state_step needs. Built once at boot from the active
/// manifest; plain data, safe to hold in .data.
typedef struct {
    /// simulation.decay.hunger_per_hour.base — hunger per hour pre-modifier.
    double hunger_base;
    /// genome.genes[name=metabolism].index — gene scaling the hunger rate.
    int metabolism_gene_index;
    /// simulation.decay.hunger_per_hour.genome_modifier.modifier_strength —
    /// rate = base * (1 + gene * strength).
    double metabolism_strength;
    /// simulation.decay.energy_regen_per_hour.base — energy per hour at
    /// zero stress.
    double energy_regen_base;
    /// simulation.decay.energy_regen_per_hour.awake_penalty_stress — regen
    /// scaled by (1 - penalty * stress).
    double awake_penalty_stress;
    /// simulation.decay.hygiene_decay_per_hour.base — hygiene lost per hour.
    double hygiene_decay_base;
    /// simulation.decay.health_drain.hunger_threshold — health drains while
    /// hunger exceeds it.
    double health_hunger_threshold;
    /// simulation.decay.health_drain.hygiene_threshold — health drains while
    /// hygiene is below it.
    double health_hygiene_threshold;
    /// simulation.decay.health_drain.rate_per_hour_above_thresholds — health
    /// lost per hour when either threshold is breached.
    double health_drain_rate;
    /// simulation.decay.stress_relax_per_hour.base — stress shed per hour.
    double stress_relax_base;
    /// simulation.decay.happiness_drift.toward_neutral_rate — happiness moves
    /// toward 0.5 by this much per hour.
    double happiness_neutral_rate;
    /// simulation.decay.happiness_drift.stimuli.play — play happiness delta.
    double stimuli_play;
    /// simulation.decay.happiness_drift.stimuli.petting — petting delta.
    double stimuli_petting;
    /// simulation.decay.happiness_drift.stimuli.neglect_penalty — negative
    /// rate applied per hour once time_since_interaction saturates at 1.0.
    double neglect_penalty;
    /// Documented constant (no manifest coefficient): feed reduces hunger by
    /// this much (animon_core Simulator.applyEvent). Applied additively.
    double feed_hunger_delta;
    /// Documented constant: clean raises hygiene by this much
    /// (Simulator.applyEvent). Applied additively.
    double clean_hygiene_delta;
    /// simulation.timestep_seconds — nominal step used by catch-up replay.
    double timestep_seconds;
    /// simulation.lifespan_days — normalizes age at input index 6.
    int lifespan_days;
    /// simulation.offline_catchup.max_steps_per_boot — catch-up step cap.
    int max_steps_per_boot;
    /// inputs[name=time_since_interaction].normalization.params.full_scale_hours
    /// — linear normalization full scale for time_since_interaction.
    double full_scale_hours;
    /// inputs[name=circadian_offset].normalization.params.phase_shift_hours —
    /// sinusoid phase shift in hours.
    double phase_shift_hours;
} sim_config_t;

/// Constants matching examples/manifests/basic.yaml schema_version 1.0.0.
/// TODO: generate from the active manifest at build time (manifest codegen)
/// so firmware and training never drift; today this is a hand-maintained
/// mirror validated by the golden-vector host tests.
sim_config_t sim_config_from_basic_manifest(void);

#ifdef __cplusplus
}
#endif

#endif  // SERVICES_SIMULATION_SIM_CONFIG_H_