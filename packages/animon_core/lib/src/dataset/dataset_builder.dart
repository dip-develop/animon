// SPDX-License-Identifier: Apache-2.0

import '../manifest/manifest.dart';
import '../simulation/simulator.dart';
import '../util/rng.dart';
import 'dataset.dart';
import 'label_policy.dart';
import 'scenario.dart';

/// Default number of simulator steps per scenario rollout (issue #13).
///
/// Rationale: random schedules only span steps `[0, kScheduleHorizon)` = 64,
/// so a rollout longer than that mostly adds decay tail after the last
/// scheduled interaction. 256 steps (4x the horizon) keeps that tail long
/// enough for post-event states to be observable while bounding each rollout
/// at ~256 [Simulator.step] calls. With the default `sampleEverySteps` of 60
/// and a 60 s timestep, one rollout covers ~4 simulated hours and yields
/// `floor(rolloutSteps / sampleEverySteps)` = 4 rows.
const int kDefaultRolloutSteps = 256;

/// Outcome of one [DatasetBuilder.generate] call (issue #13).
///
/// [rows] are shuffled and split-ready: indices `[0, trainCount)` form the
/// training partition and `[trainCount, rows.length)` the validation
/// partition. [completed] is true only when the requested `minSamples` was
/// reached (and [rows] was truncated to exactly that many); false means the
/// rollout budget or the scenario list ran out first, so [rows] holds fewer
/// rows than requested.
class DatasetResult {
  const DatasetResult({
    required this.rows,
    required this.trainCount,
    required this.completed,
  });

  /// Shuffled dataset rows in schema order (see schemas/dataset.schema.json).
  final List<DatasetRow> rows;

  /// Number of leading rows belonging to the training partition.
  final int trainCount;

  /// Whether `minSamples` was reached; false means an early stop with fewer
  /// rows than requested.
  final bool completed;
}

/// Generates weakly-supervised datasets by rolling seeded [Scenario]s through
/// the [Simulator] and sampling rows every `sampleEverySteps` steps
/// (issue #13).
///
/// Strategy: many short seeded rollouts with periodic sampling, not one
/// full-lifespan rollout. Each scenario is rolled out from its initial state
/// for at most [rolloutSteps] steps; after every step whose 0-based index is
/// `k * sampleEverySteps - 1` a row is emitted from the post-step state via
/// [DatasetRow.fromInputAndLabels]. Generation stops as soon as `minSamples`
/// rows exist (the surplus is truncated) or the scenario list / [maxRollouts]
/// budget is exhausted.
///
/// Determinism: all randomness flows through [Rng]; the train/val shuffle is a
/// Fisher-Yates pass seeded by an FNV-1a 32-bit hash of every input scenario's
/// seed (in list order), so identical inputs produce byte-identical rows and
/// split order.
///
/// Runtime characteristics with defaults: at most `maxRollouts *
/// floor(rolloutSteps / sampleEverySteps)` = 4000 rows for up to 1000 rollouts
/// of 256 simulator steps each (~256k steps total) — pure Dart, expected to
/// finish in well under a second per thousand rollouts on a modern CPU.
class DatasetBuilder {
  const DatasetBuilder({
    this.sampleEverySteps = 60,
    this.maxRollouts = 1000,
    this.rolloutSteps = kDefaultRolloutSteps,
  });

  /// Emit one row after every this-many simulator steps; must be >= 1.
  final int sampleEverySteps;

  /// Maximum number of scenarios to roll out; must be >= 1.
  final int maxRollouts;

  /// Simulator steps per scenario rollout; must be >= 1. See
  /// [kDefaultRolloutSteps] for the rationale behind the default.
  final int rolloutSteps;

  /// Rolls out [scenarios] (up to [maxRollouts] of them) and returns a
  /// shuffled, split-ready result targeting `minSamples` rows.
  ///
  /// When [minSamples] is null it defaults to `manifest.dataset.minSamples`.
  /// The train/val cut comes from `manifest.dataset.trainValSplit`, which must
  /// hold exactly two elements whose first lies in (0, 1) and whose sum is 1
  /// within 1e-6; otherwise a [FormatException] is thrown. Throws
  /// [ArgumentError] for non-positive constructor fields or `minSamples`.
  DatasetResult generate(
    Manifest manifest,
    List<Scenario> scenarios, {
    required LabelPolicy labels,
    int? minSamples,
  }) {
    if (sampleEverySteps < 1) {
      throw ArgumentError.value(sampleEverySteps, 'sampleEverySteps');
    }
    if (maxRollouts < 1) {
      throw ArgumentError.value(maxRollouts, 'maxRollouts');
    }
    if (rolloutSteps < 1) {
      throw ArgumentError.value(rolloutSteps, 'rolloutSteps');
    }
    final target = minSamples ?? manifest.dataset.minSamples;
    if (target < 1) {
      throw ArgumentError.value(target, 'minSamples');
    }
    final split = manifest.dataset.trainValSplit;
    if (split.length != 2 ||
        split.first <= 0 ||
        split.first >= 1 ||
        (split.fold<double>(0, (a, b) => a + b) - 1).abs() > 1e-6) {
      throw FormatException(
          'dataset.train_val_split must have its first element in (0, 1) and '
          'sum to 1 within 1e-6, got $split');
    }

    final sim = Simulator(manifest);
    final timestepSeconds = manifest.simulation.timestepSeconds.toDouble();
    final lifespanDays = manifest.simulation.lifespanDays;

    final rows = <DatasetRow>[];
    final budget =
        scenarios.length < maxRollouts ? scenarios.length : maxRollouts;
    for (var i = 0; i < budget && rows.length < target; i++) {
      final scenario = scenarios[i];
      var state = scenario.initialState();
      for (var step = 0; step < rolloutSteps; step++) {
        state = sim.step(
          state,
          deltaSeconds: timestepSeconds,
          events: scenario.schedule[step] ?? const <SimEvent>{},
        );
        if ((step + 1) % sampleEverySteps == 0) {
          rows.add(DatasetRow.fromInputAndLabels(
            state.toInputVector(lifespanDays),
            labels.labelFor(state),
          ));
          if (rows.length >= target) break;
        }
      }
    }

    final truncated = rows.length > target ? rows.sublist(0, target) : rows;
    _shuffle(truncated, scenarios);
    final trainCount = (split.first * truncated.length).floor();
    return DatasetResult(
      rows: truncated,
      trainCount: trainCount,
      completed: truncated.length == target,
    );
  }

  /// Fisher-Yates driven by [Rng] seeded from the scenario seeds, so the same
  /// inputs always yield the same order.
  static void _shuffle(List<DatasetRow> rows, List<Scenario> scenarios) {
    final rng = Rng(_shuffleSeed(scenarios));
    for (var i = rows.length - 1; i > 0; i--) {
      final j = rng.nextInt(i + 1);
      final tmp = rows[i];
      rows[i] = rows[j];
      rows[j] = tmp;
    }
  }

  /// FNV-1a 32-bit hash over every scenario seed, in list order.
  static int _shuffleSeed(List<Scenario> scenarios) {
    var hash = 0x811C9DC5;
    for (final scenario in scenarios) {
      hash ^= scenario.seed & 0xFFFFFFFF;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }
}
