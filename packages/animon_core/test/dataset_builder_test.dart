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
