// SPDX-License-Identifier: Apache-2.0

import '../manifest/manifest.dart';

/// Typed view over the free-form `simulation.decay` manifest block
/// ([DecaySpec.raw]). Every coefficient the [Simulator] uses comes from here;
/// nothing is hardcoded. Throws [FormatException] when a required key is
/// missing or has the wrong type, so bad manifests fail loudly at construction
/// time instead of mid-rollout.
class DecayParams {
  factory DecayParams.from(DecaySpec spec) {
    final raw = spec.raw;

    double number(String path) {
      final value = _resolve(raw, path);
      if (value is! num) {
        throw FormatException('simulation.decay.$path: expected a number');
      }
      return value.toDouble();
    }

    Map<String, Object?> map(String path) {
      final value = _resolve(raw, path);
      if (value is! Map<String, Object?>) {
        throw FormatException('simulation.decay.$path: expected a mapping');
      }
      return value;
    }

    final hunger = map('hunger_per_hour');
    final modifier = hunger['genome_modifier'];
    if (modifier is! Map<String, Object?> || modifier['gene'] is! String) {
      throw FormatException(
          'simulation.decay.hunger_per_hour.genome_modifier: expected '
          '{gene: <name>, modifier_strength: <number>}');
    }
    final strength = modifier['modifier_strength'];
    if (strength is! num) {
      throw FormatException('simulation.decay.hunger_per_hour.genome_modifier.'
          'modifier_strength: expected a number');
    }

    final happiness = map('happiness_drift');
    final stimuli = happiness['stimuli'];
    if (stimuli is! Map<String, Object?>) {
      throw FormatException(
          'simulation.decay.happiness_drift.stimuli: expected a mapping');
    }

    return DecayParams._(
      hungerBase: number('hunger_per_hour.base'),
      metabolismGene: modifier['gene'] as String,
      metabolismStrength: strength.toDouble(),
      energyRegenBase: number('energy_regen_per_hour.base'),
      awakePenaltyStress: number('energy_regen_per_hour.awake_penalty_stress'),
      hygieneDecayBase: number('hygiene_decay_per_hour.base'),
      healthHungerThreshold: number('health_drain.hunger_threshold'),
      healthHygieneThreshold: number('health_drain.hygiene_threshold'),
      healthDrainRate: number('health_drain.rate_per_hour_above_thresholds'),
      stressRelaxBase: number('stress_relax_per_hour.base'),
      happinessNeutralRate: number('happiness_drift.toward_neutral_rate'),
      stimuliPlay: _stimulus(stimuli, 'play'),
      stimuliPetting: _stimulus(stimuli, 'petting'),
      neglectPenalty: _stimulus(stimuli, 'neglect_penalty'),
    );
  }

  static double _stimulus(Map<String, Object?> stimuli, String key) {
    final value = stimuli[key];
    if (value is! num) {
      throw FormatException(
          'simulation.decay.happiness_drift.stimuli.$key: expected a number');
    }
    return value.toDouble();
  }

  static Object? _resolve(Map<String, Object?> raw, String path) {
    Object? current = raw;
    for (final key in path.split('.')) {
      if (current is! Map<String, Object?> || !current.containsKey(key)) {
        throw FormatException('simulation.decay.$path: missing key');
      }
      current = current[key];
    }
    return current;
  }

  const DecayParams._({
    required this.hungerBase,
    required this.metabolismGene,
    required this.metabolismStrength,
    required this.energyRegenBase,
    required this.awakePenaltyStress,
    required this.hygieneDecayBase,
    required this.healthHungerThreshold,
    required this.healthHygieneThreshold,
    required this.healthDrainRate,
    required this.stressRelaxBase,
    required this.happinessNeutralRate,
    required this.stimuliPlay,
    required this.stimuliPetting,
    required this.neglectPenalty,
  });

  /// `hunger_per_hour.base`: hunger gained per hour before genome modifiers.
  final double hungerBase;

  /// Genome gene whose value scales the hunger rate (see
  /// [metabolismStrength]).
  final String metabolismGene;

  /// `genome_modifier.modifier_strength`: hunger rate multiplier is
  /// base * (1 + geneValue * strength).
  final double metabolismStrength;

  /// `energy_regen_per_hour.base`: energy regained per hour at zero stress.
  final double energyRegenBase;

  /// `energy_regen_per_hour.awake_penalty_stress`: regen is scaled by
  /// (1 - penalty * stress), so a stressed pet recovers more slowly.
  final double awakePenaltyStress;

  /// `hygiene_decay_per_hour.base`: hygiene lost per hour.
  final double hygieneDecayBase;

  /// `health_drain.hunger_threshold`: health drains while hunger exceeds it.
  final double healthHungerThreshold;

  /// `health_drain.hygiene_threshold`: health drains while hygiene is below
  /// it.
  final double healthHygieneThreshold;

  /// `health_drain.rate_per_hour_above_thresholds`: health lost per hour
  /// when either threshold is breached.
  final double healthDrainRate;

  /// `stress_relax_per_hour.base`: stress shed per hour.
  final double stressRelaxBase;

  /// `happiness_drift.toward_neutral_rate`: happiness moves toward the
  /// neutral value (0.5) by this much per hour.
  final double happinessNeutralRate;

  /// `happiness_drift.stimuli.play`: happiness delta for a play event.
  final double stimuliPlay;

  /// `happiness_drift.stimuli.petting`: happiness delta for a petting event.
  final double stimuliPetting;

  /// `happiness_drift.stimuli.neglect_penalty`: negative happiness rate
  /// applied per hour once time_since_interaction is fully saturated (1.0).
  final double neglectPenalty;
}
