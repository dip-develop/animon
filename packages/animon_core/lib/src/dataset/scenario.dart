// SPDX-License-Identifier: Apache-2.0

import '../manifest/manifest.dart';
import '../model/pet_state.dart';
import '../simulation/simulator.dart';
import '../util/rng.dart';

/// Number of genes a [Scenario] genome must cover (PetState.genome indices
/// 0-5). src/model/genome.dart is still a stub, so genomes travel as plain
/// doubles; revisit when the typed Genome lands.
const int kScenarioGenomeLength = 6;

/// Upper bound on the step index space of a random scenario's schedule.
const int kScheduleHorizon = 64;

/// Maximum number of sampled interaction entries per random scenario.
const int kMaxScheduleEntries = 8;

/// One dataset-generation scenario (issue #13): a fixed [seed], a [genome],
/// the starting [initial] state and a sparse [schedule] mapping step indices
/// to caregiver interactions.
class Scenario {
  /// Throws [ArgumentError] unless [genome] holds exactly
  /// [kScenarioGenomeLength] values in [0, 1] and every [schedule] key is
  /// >= 0. [seed] is an int by type; 0 is allowed because [Rng] remaps it
  /// to 1.
  Scenario({
    required this.seed,
    required this.genome,
    required this.initial,
    this.schedule = const {},
  }) {
    if (genome.length != kScenarioGenomeLength) {
      throw ArgumentError.value(
          genome.length, 'genome', 'expected $kScenarioGenomeLength genes');
    }
    for (final gene in genome) {
      if (gene < 0 || gene > 1) {
        throw ArgumentError.value(gene, 'genome', 'values must be in [0, 1]');
      }
    }
    for (final key in schedule.keys) {
      if (key < 0) {
        throw ArgumentError.value(key, 'schedule', 'keys must be >= 0');
      }
    }
  }

  final int seed;
  final List<double> genome;
  final PetState initial;

  /// Interaction events per step index; keys are >= 0.
  final Map<int, Set<SimEvent>> schedule;

  /// [initial] with this scenario's [genome] applied via copyWith. A fresh
  /// list is handed out so callers cannot mutate the scenario's genome.
  PetState initialState() => initial.copyWith(genome: List<double>.of(genome));
}

/// Builds a fully random [Scenario] from [rng] and the manifest's gene ranges
/// (issue #13 dataset builder). Fully deterministic given [rng].
///
/// Sampling choices:
/// - seed: uniform in [1, 2^31 - 1] (`rng.nextInt(0x7FFFFFFF) + 1`); 0 is
///   excluded so a scenario's seed always identifies its Rng stream.
/// - genome[i]: uniform in the manifest gene whose `index == i`, via
///   `rangeMin + nextDouble() * (rangeMax - rangeMin)`; if the manifest has
///   no gene at that index, or its range is inverted, falls back to [0, 1].
/// - initial: PetState defaults with ageDays 0 and the sampled genome.
/// - schedule: `1 + rng.nextInt(kMaxScheduleEntries)` entries (so at most
///   [kMaxScheduleEntries] distinct steps); each entry picks a step in
///   `[0, kScheduleHorizon)` and adds `1 + rng.nextInt(3)` uniformly drawn
///   SimEvent values (duplicates within one step collapse via Set). Keys are
///   therefore always >= 0 and non-empty.
Scenario randomScenario(Rng rng, Manifest manifest) {
  final seed = rng.nextInt(0x7FFFFFFF) + 1;
  final genome = [
    for (var i = 0; i < kScenarioGenomeLength; i++)
      _sampleGene(rng, manifest, i),
  ];
  final schedule = <int, Set<SimEvent>>{};
  final entries = 1 + rng.nextInt(kMaxScheduleEntries);
  for (var e = 0; e < entries; e++) {
    final step = rng.nextInt(kScheduleHorizon);
    final events = schedule.putIfAbsent(step, () => <SimEvent>{});
    final count = 1 + rng.nextInt(3);
    for (var k = 0; k < count; k++) {
      events.add(SimEvent.values[rng.nextInt(SimEvent.values.length)]);
    }
  }
  return Scenario(
    seed: seed,
    genome: genome,
    initial: PetState(genome: List<double>.of(genome), ageDays: 0),
    schedule: schedule,
  );
}

double _sampleGene(Rng rng, Manifest manifest, int index) {
  for (final gene in manifest.genome.genes) {
    if (gene.index == index && gene.rangeMax >= gene.rangeMin) {
      return gene.rangeMin + rng.nextDouble() * (gene.rangeMax - gene.rangeMin);
    }
  }
  // No usable declared range for this gene index: sample [0, 1).
  return rng.nextDouble();
}
