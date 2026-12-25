// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:animon_core/animon_core.dart';
import 'package:test/test.dart';

String _repoRoot() {
  var dir = Directory.current;
  while (!Directory('${dir.path}/examples').existsSync()) {
    final parent = dir.parent;
    if (parent.path == dir.path) {
      throw StateError('Could not locate repo root from ${Directory.current}');
    }
    dir = parent;
  }
  return dir.path;
}

Manifest _canonicalManifest() => parseManifestYaml(
    File('${_repoRoot()}/examples/manifests/basic.yaml').readAsStringSync());

List<Scenario> _scenarios(int count, int seed) => [
      for (var i = 0; i < count; i++)
        randomScenario(Rng(seed + i), _canonicalManifest())
    ];

bool _deepEquals(List<double> a, List<double> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Replays the generate() rollout loop without the shuffle step, so tests can
/// compare a shuffled result against its pre-shuffle order.
List<DatasetRow> _unshuffledRows(
  Manifest manifest,
  List<Scenario> scenarios, {
  required int sampleEverySteps,
  required int maxRollouts,
  required int rolloutSteps,
  required int minSamples,
}) {
  const labels = HeuristicLabeler();
  final sim = Simulator(manifest);
  final timestepSeconds = manifest.simulation.timestepSeconds.toDouble();
  final lifespanDays = manifest.simulation.lifespanDays;
  final rows = <DatasetRow>[];
  final budget =
      scenarios.length < maxRollouts ? scenarios.length : maxRollouts;
  for (var i = 0; i < budget && rows.length < minSamples; i++) {
    var state = scenarios[i].initialState();
    for (var step = 0; step < rolloutSteps; step++) {
      state = sim.step(
        state,
        deltaSeconds: timestepSeconds,
        events: scenarios[i].schedule[step] ?? const <SimEvent>{},
      );
      if ((step + 1) % sampleEverySteps == 0) {
        rows.add(DatasetRow.fromInputAndLabels(
          state.toInputVector(lifespanDays),
          labels.labelFor(state),
        ));
        if (rows.length >= minSamples) break;
      }
    }
  }
  return rows;
}

Manifest _manifestWithTrainValSplit(String splitYaml) => parseManifestYaml(
      File('${_repoRoot()}/examples/manifests/basic.yaml')
          .readAsStringSync()
          .replaceAll(
              'train_val_split: [0.9, 0.1]', 'train_val_split: $splitYaml'),
    );

Manifest _manifestWithMinSamples(int minSamples) => parseManifestYaml(
      File('${_repoRoot()}/examples/manifests/basic.yaml')
          .readAsStringSync()
          .replaceAll('min_samples: 10000', 'min_samples: $minSamples'),
    );

void main() {
  final manifest = _canonicalManifest();
  const labels = HeuristicLabeler();

  group('DatasetBuilder determinism', () {
    test('identical inputs produce identical rows and trainCount', () {
      final scenarios = _scenarios(12, 42);
      final builder =
          DatasetBuilder(sampleEverySteps: 3, maxRollouts: 12, rolloutSteps: 9);
      final a =
          builder.generate(manifest, scenarios, labels: labels, minSamples: 20);
      final b =
          builder.generate(manifest, scenarios, labels: labels, minSamples: 20);
      expect(b.trainCount, a.trainCount);
      expect(b.rows.length, a.rows.length);
      for (var i = 0; i < a.rows.length; i++) {
        expect(b.rows[i].values, a.rows[i].values);
      }
    });

    test('shuffle permutes rows away from the pre-shuffle scenario order', () {
      // The determinism test above would also pass with a no-op shuffle, so
      // pin that _shuffle really reorders: replay the same rollout loop
      // without shuffling and require at least one position to differ while
      // the multiset of rows stays identical (permutation, not corruption).
      final scenarios = _scenarios(12, 42);
      const sampleEverySteps = 3;
      const maxRollouts = 12;
      const rolloutSteps = 9;
      const minSamples = 20;
      final builder = DatasetBuilder(
        sampleEverySteps: sampleEverySteps,
        maxRollouts: maxRollouts,
        rolloutSteps: rolloutSteps,
      );
      final shuffled = builder.generate(manifest, scenarios,
          labels: labels, minSamples: minSamples);
      final unshuffled = _unshuffledRows(
        manifest,
        scenarios,
        sampleEverySteps: sampleEverySteps,
        maxRollouts: maxRollouts,
        rolloutSteps: rolloutSteps,
        minSamples: minSamples,
      );
      expect(shuffled.rows.length, unshuffled.length);
      var differing = 0;
      for (var i = 0; i < shuffled.rows.length; i++) {
        if (!_deepEquals(shuffled.rows[i].values, unshuffled[i].values)) {
          differing++;
        }
      }
      expect(differing, greaterThan(0));
      final shuffledKeys = [for (final row in shuffled.rows) row.toJsonLine()]
        ..sort();
      final unshuffledKeys = [for (final row in unshuffled) row.toJsonLine()]
        ..sort();
      expect(shuffledKeys, equals(unshuffledKeys));
    });
  });

  group('DatasetBuilder minSamples default', () {
    test('falls back to manifest.dataset.minSamples when omitted', () {
      // basic.yaml declares min_samples: 10000; string-replace it with 3 so
      // the defaulted target is reachable within a tiny rollout budget. With
      // sampleEverySteps 4 / rolloutSteps 8 each rollout yields 2 rows, so 8
      // scenarios give ample margin over the target of 3.
      final scenarios = _scenarios(8, 3);
      final builder =
          DatasetBuilder(sampleEverySteps: 4, maxRollouts: 8, rolloutSteps: 8);
      final result = builder.generate(_manifestWithMinSamples(3), scenarios,
          labels: labels);
      expect(result.rows.length, 3);
      expect(result.completed, isTrue);
    });

    test('stops below the manifest target when the budget runs out', () {
      // basic.yaml's min_samples: 10000 stays in place; a tiny rollout budget
      // stops far below it, so completed == false proves the manifest value
      // was used as the target (an explicit small override would complete).
      final scenarios = _scenarios(2, 3);
      final builder =
          DatasetBuilder(sampleEverySteps: 4, maxRollouts: 2, rolloutSteps: 8);
      final result = builder.generate(manifest, scenarios, labels: labels);
      expect(result.rows.length, lessThan(manifest.dataset.minSamples));
      expect(result.completed, isFalse);
    });

    test('explicit minSamples overrides the manifest value', () {
      final scenarios = _scenarios(2, 3);
      final builder =
          DatasetBuilder(sampleEverySteps: 4, maxRollouts: 2, rolloutSteps: 8);
      final result =
          builder.generate(manifest, scenarios, labels: labels, minSamples: 2);
      expect(result.rows.length, 2);
      expect(result.completed, isTrue);
    });
  });

  group('validation', () {
    test('non-positive constructor fields throw ArgumentError', () {
      final scenarios = _scenarios(1, 1);
      const labels = HeuristicLabeler();
      expect(
        () => DatasetBuilder(sampleEverySteps: 0)
            .generate(manifest, scenarios, labels: labels),
        throwsArgumentError,
      );
      expect(
        () => DatasetBuilder(maxRollouts: 0)
            .generate(manifest, scenarios, labels: labels),
        throwsArgumentError,
      );
      expect(
        () => DatasetBuilder(rolloutSteps: 0)
            .generate(manifest, scenarios, labels: labels),
        throwsArgumentError,
      );
    });

    test('non-positive minSamples throws ArgumentError', () {
      final scenarios = _scenarios(1, 1);
      expect(
        () => DatasetBuilder().generate(manifest, scenarios,
            labels: const HeuristicLabeler(), minSamples: 0),
        throwsArgumentError,
      );
    });

    test('invalid trainValSplit throws FormatException', () {
      final scenarios = _scenarios(1, 1);
      const builder = DatasetBuilder();
      // First element outside (0, 1).
      expect(
        () => builder.generate(
            _manifestWithTrainValSplit('[1.5, -0.5]'), scenarios,
            labels: const HeuristicLabeler()),
        throwsFormatException,
      );
      // Sum far from 1.
      expect(
        () => builder.generate(
            _manifestWithTrainValSplit('[0.5, 0.2]'), scenarios,
            labels: const HeuristicLabeler()),
        throwsFormatException,
      );
      // Wrong length (N3 guard).
      expect(
        () => builder.generate(
            _manifestWithTrainValSplit('[0.5, 0.25, 0.25]'), scenarios,
            labels: const HeuristicLabeler()),
        throwsFormatException,
      );
    });

    test('empty scenario list yields empty rows without crashing', () {
      final result = DatasetBuilder()
          .generate(manifest, const [], labels: const HeuristicLabeler());
      expect(result.rows, isEmpty);
      expect(result.trainCount, 0);
      expect(result.completed, isFalse);
    });
  });

  group('DatasetBuilder row counts', () {
    test('reaches minSamples and truncates exactly at it', () {
      final scenarios = _scenarios(30, 7);
      final builder =
          DatasetBuilder(sampleEverySteps: 1, maxRollouts: 30, rolloutSteps: 8);
      final result =
          builder.generate(manifest, scenarios, labels: labels, minSamples: 50);
      expect(result.rows.length, 50);
      expect(result.completed, isTrue);
    });

    test('stops below minSamples when the rollout budget is exhausted', () {
      final scenarios = _scenarios(30, 7);
      // One rollout of 4 steps sampled every 2 steps yields 2 rows.
      final builder =
          DatasetBuilder(sampleEverySteps: 2, maxRollouts: 1, rolloutSteps: 4);
      final result =
          builder.generate(manifest, scenarios, labels: labels, minSamples: 10);
      expect(result.rows.length, 2);
      expect(result.completed, isFalse);
    });
  });

  group('DatasetBuilder schema ranges (dataset_lint mirror)', () {
    test('all generated rows satisfy the dataset schema', () {
      final scenarios = _scenarios(10, 99);
      final builder =
          DatasetBuilder(sampleEverySteps: 2, maxRollouts: 10, rolloutSteps: 8);
      final result =
          builder.generate(manifest, scenarios, labels: labels, minSamples: 40);
      expect(result.rows, isNotEmpty);
      for (final row in result.rows) {
        final v = row.values;
        expect(v.length, 26);
        for (final value in v) {
          expect(value.isFinite, isTrue);
        }
        for (var i = 0; i <= 15; i++) {
          expect(v[i], inInclusiveRange(0.0, 1.0), reason: 'x$i');
        }
        expect(v[16], inInclusiveRange(-1.0, 1.0), reason: 'x16');
        final actionSum = v.sublist(17, 24).fold<double>(0, (a, b) => a + b);
        expect((actionSum - 1.0).abs(), lessThanOrEqualTo(1e-3));
        expect(v[24], inInclusiveRange(0.0, 1.0), reason: 'y7');
        expect(v[25], inInclusiveRange(0.0, 1.0), reason: 'y8');
      }
    });
  });

  group('DatasetBuilder train/val split', () {
    test(
        'trainCount is floor(trainValSplit[0] * rows.length) and partitions all rows',
        () {
      final scenarios = _scenarios(12, 5);
      final builder =
          DatasetBuilder(sampleEverySteps: 2, maxRollouts: 12, rolloutSteps: 8);
      final result =
          builder.generate(manifest, scenarios, labels: labels, minSamples: 37);
      expect(result.rows.length, 37);
      expect(result.trainCount, (0.9 * 37).floor());
      expect(result.trainCount + (result.rows.length - result.trainCount),
          result.rows.length);
      expect(result.trainCount, greaterThan(0));
      expect(result.rows.length - result.trainCount, greaterThan(0));
    });
  });

  group('DatasetBuilder schedule effect', () {
    test('a feed event lowers the hunger input versus no event', () {
      final base = PetState(genome: [0.5, 0.5, 0.5, 0.5, 0.5, 0.5], ageDays: 0);
      const genome = [0.5, 0.5, 0.5, 0.5, 0.5, 0.5];
      final withFeed = Scenario(
        seed: 1,
        genome: genome,
        initial: base,
        schedule: const {
          0: {SimEvent.feed}
        },
      );
      final withoutFeed = Scenario(
        seed: 1,
        genome: genome,
        initial: base,
      );
      final builder =
          DatasetBuilder(sampleEverySteps: 1, maxRollouts: 2, rolloutSteps: 4);
      final fed =
          builder.generate(manifest, [withFeed], labels: labels, minSamples: 1);
      final plain = builder.generate(manifest, [withoutFeed],
          labels: labels, minSamples: 1);
      // Input index 7 is hunger (x7): genome occupies x0..x5, age x6.
      const hungerIndex = 7;
      expect(fed.rows.first.values[hungerIndex],
          lessThan(plain.rows.first.values[hungerIndex] - 0.1));
    });
  });
}
