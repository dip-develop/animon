// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:animon_core/animon_core.dart';
import 'package:test/test.dart';

/// Resolves the repo root by walking up from the test's working directory
/// until examples/ is found (same strategy as simulator_test.dart).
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

void main() {
  group('Scenario', () {
    test('rejects wrong genome length', () {
      expect(
        () => Scenario(
          seed: 1,
          genome: [0.5, 0.5, 0.5],
          initial: PetState(genome: [0.5, 0.5, 0.5], ageDays: 0),
        ),
        throwsArgumentError,
      );
    });

    test('rejects out-of-range genome values', () {
      expect(
        () => Scenario(
          seed: 1,
          genome: [-0.1, 0, 0.5, 0.5, 0.5, 0.5],
          initial: PetState(genome: [0, 0, 0.5, 0.5, 0.5, 0.5], ageDays: 0),
        ),
        throwsArgumentError,
      );
      expect(
        () => Scenario(
          seed: 1,
          genome: [0, 0.5, 0.5, 0.5, 0.5, 1.5],
          initial: PetState(genome: [0, 0.5, 0.5, 0.5, 0.5, 1], ageDays: 0),
        ),
        throwsArgumentError,
      );
    });

    test('rejects negative schedule keys', () {
      expect(
        () => Scenario(
          seed: 1,
          genome: [0.5, 0.5, 0.5, 0.5, 0.5, 0.5],
          initial: PetState(genome: [0.5, 0.5, 0.5, 0.5, 0.5, 0.5], ageDays: 0),
          schedule: const {
            -1: {SimEvent.feed}
          },
        ),
        throwsArgumentError,
      );
    });

    test('initialState applies the scenario genome', () {
      final scenario = Scenario(
        seed: 7,
        genome: [0.1, 0.2, 0.3, 0.4, 0.5, 0.6],
        initial: PetState(genome: [0, 0, 0, 0, 0, 0], ageDays: 3),
      );
      final state = scenario.initialState();
      expect(state.genome, [0.1, 0.2, 0.3, 0.4, 0.5, 0.6]);
      expect(state.ageDays, 3);
    });
  });

  group('randomScenario', () {
    test('same seed and manifest produce identical scenarios', () {
      final manifest = _canonicalManifest();
      final a = randomScenario(Rng(42), manifest);
      final b = randomScenario(Rng(42), manifest);
      expect(a.seed, b.seed);
      expect(a.genome, b.genome);
      expect(a.initial, b.initial);
      expect(a.schedule.keys.toSet(), b.schedule.keys.toSet());
      for (final step in a.schedule.keys) {
        expect(a.schedule[step], b.schedule[step]);
      }
    });

    test('genome values stay within manifest gene ranges', () {
      final manifest = _canonicalManifest();
      for (var seed = 1; seed <= 50; seed++) {
        final scenario = randomScenario(Rng(seed), manifest);
        expect(scenario.genome.length, kScenarioGenomeLength);
        for (var i = 0; i < kScenarioGenomeLength; i++) {
          final gene = manifest.genome.genes.firstWhere((g) => g.index == i);
          expect(scenario.genome[i],
              inInclusiveRange(gene.rangeMin, gene.rangeMax),
              reason: 'seed $seed gene $i');
        }
      }
    });

    test('produces valid sparse schedules', () {
      final manifest = _canonicalManifest();
      for (var seed = 1; seed <= 50; seed++) {
        final scenario = randomScenario(Rng(seed), manifest);
        expect(scenario.schedule, isNotEmpty);
        expect(
            scenario.schedule.length, lessThanOrEqualTo(kMaxScheduleEntries));
        for (final entry in scenario.schedule.entries) {
          expect(entry.key, greaterThanOrEqualTo(0));
          expect(entry.key, lessThan(kScheduleHorizon));
          expect(entry.value, isNotEmpty);
          expect(entry.value.every(SimEvent.values.contains), isTrue);
        }
      }
    });

    test('seed is a positive int within the documented range', () {
      final manifest = _canonicalManifest();
      for (var seed = 1; seed <= 20; seed++) {
        final scenario = randomScenario(Rng(seed), manifest);
        expect(scenario.seed, inInclusiveRange(1, 0x7FFFFFFF));
      }
    });

    test('initial state carries the sampled genome and default age', () {
      final manifest = _canonicalManifest();
      final scenario = randomScenario(Rng(99), manifest);
      expect(scenario.initial.genome, scenario.genome);
      expect(scenario.initial.ageDays, 0);
    });
  });
}
