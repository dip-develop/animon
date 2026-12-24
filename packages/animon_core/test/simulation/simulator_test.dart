// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:animon_core/animon_core.dart';
import 'package:test/test.dart';

/// Resolves the repo root by walking up from the test's working directory
/// until examples/ is found (same strategy as manifest_test.dart).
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

PetState _state({
  List<double>? genome,
  double ageDays = 0,
  double hunger = 0.5,
  double energy = 0.8,
  double health = 1.0,
  double hygiene = 0.8,
  double happiness = 0.5,
  double stress = 0.2,
  double timeSinceInteraction = 0.0,
}) {
  return PetState(
    genome: genome ?? List.filled(6, 0.5),
    ageDays: ageDays,
    hunger: hunger,
    energy: energy,
    health: health,
    hygiene: hygiene,
    happiness: happiness,
    stress: stress,
    timeSinceInteraction: timeSinceInteraction,
  );
}

void main() {
  late Manifest manifest;
  late Simulator simulator;

  setUpAll(() {
    manifest = _canonicalManifest();
    simulator = Simulator(manifest);
  });

  group('clamping invariants', () {
    test('10k adversarial steps keep every parameter in range', () {
      var state = _state(hunger: 1.0, hygiene: 0.0, health: 0.0);
      // Adversarial mix: oversized deltas, extreme events, saturated fields.
      for (var i = 0; i < 10000; i++) {
        final delta = [0.0, 1.0, 60.0, 3600.0, 86400.0][i % 5];
        final events = <SimEvent>{
          if (i % 7 == 0) SimEvent.feed,
          if (i % 11 == 0) SimEvent.play,
          if (i % 13 == 0) SimEvent.clean,
          if (i % 17 == 0) SimEvent.pet,
          SimEvent.noop,
        };
        state = simulator.step(state, deltaSeconds: delta, events: events);

        expect(state.hunger, inInclusiveRange(0, 1), reason: 'step $i');
        expect(state.energy, inInclusiveRange(0, 1), reason: 'step $i');
        expect(state.health, inInclusiveRange(0, 1), reason: 'step $i');
        expect(state.hygiene, inInclusiveRange(0, 1), reason: 'step $i');
        expect(state.happiness, inInclusiveRange(0, 1), reason: 'step $i');
        expect(state.stress, inInclusiveRange(0, 1), reason: 'step $i');
        expect(state.discipline, inInclusiveRange(0, 1), reason: 'step $i');
        expect(state.trust, inInclusiveRange(0, 1), reason: 'step $i');
        expect(state.timeSinceInteraction, inInclusiveRange(0, 1),
            reason: 'step $i');
        expect(state.circadianOffset, inInclusiveRange(-1, 1),
            reason: 'step $i');
        expect(state.ageDays, greaterThanOrEqualTo(0), reason: 'step $i');
      }
    });

    test('copyWith clamps out-of-range inputs', () {
      final state = _state().copyWith(
        hunger: 5,
        stress: -3,
        circadianOffset: 42,
        ageDays: -10,
      );
      expect(state.hunger, 1.0);
      expect(state.stress, 0.0);
      expect(state.circadianOffset, 1.0);
      expect(state.ageDays, 0.0);
    });

    test('toInputVector yields 17 normalized values', () {
      final vector = _state(ageDays: 365).toInputVector(365);
      expect(vector.length, 17);
      expect(vector[6], 1.0); // age fully normalized at lifespan
      for (final v in vector.sublist(0, 16)) {
        expect(v, inInclusiveRange(0, 1));
      }
      expect(vector[16], inInclusiveRange(-1, 1));
    });
  });

  group('decay directionality', () {
    test('hunger rises over time', () {
      final before = _state(hunger: 0.3);
      final after = simulator.step(before, deltaSeconds: 3600);
      expect(after.hunger, greaterThan(before.hunger));
    });

    test('metabolism gene scales the hunger rate', () {
      final low = _state(genome: List.filled(6, 0.0), hunger: 0.3);
      final high = _state(genome: List.filled(6, 1.0), hunger: 0.3);
      final lowGain =
          simulator.step(low, deltaSeconds: 3600).hunger - low.hunger;
      final highGain =
          simulator.step(high, deltaSeconds: 3600).hunger - high.hunger;
      expect(highGain, greaterThan(lowGain));
    });

    test('health drains above hunger threshold', () {
      final starving = _state(hunger: 0.9, hygiene: 0.8);
      final after = simulator.step(starving, deltaSeconds: 3600);
      expect(after.health, lessThan(starving.health));
    });

    test('health drains below hygiene threshold', () {
      final dirty = _state(hunger: 0.5, hygiene: 0.2);
      final after = simulator.step(dirty, deltaSeconds: 3600);
      expect(after.health, lessThan(dirty.health));
    });

    test('health is stable within thresholds', () {
      final healthy = _state(hunger: 0.5, hygiene: 0.8);
      final after = simulator.step(healthy, deltaSeconds: 3600);
      expect(after.health, healthy.health);
    });

    test('hygiene decays and stress relaxes', () {
      final state = _state(stress: 0.5);
      final after = simulator.step(state, deltaSeconds: 3600);
      expect(after.hygiene, lessThan(state.hygiene));
      expect(after.stress, lessThan(state.stress));
    });

    test('happiness drifts toward neutral from below', () {
      final sad = _state(happiness: 0.2);
      final after = simulator.step(sad, deltaSeconds: 3600);
      expect(after.happiness, greaterThan(sad.happiness));
      expect(after.happiness, lessThanOrEqualTo(0.5));
    });

    test('neglect penalty applies once time_since_interaction saturates', () {
      final neglected = _state(happiness: 0.9, timeSinceInteraction: 1.0);
      final after = simulator.step(neglected, deltaSeconds: 3600);
      // Drift toward neutral (down) plus neglect penalty (down).
      expect(after.happiness, lessThan(0.9));
    });

    test('events reset time_since_interaction', () {
      final stale = _state(timeSinceInteraction: 0.8);
      final after =
          simulator.step(stale, deltaSeconds: 60, events: {SimEvent.pet});
      expect(after.timeSinceInteraction, lessThan(0.1));
    });

    test('play and pet use manifest stimuli constants', () {
      final base = _state(happiness: 0.3);
      final played =
          simulator.step(base, deltaSeconds: 0, events: {SimEvent.play});
      final petted =
          simulator.step(base, deltaSeconds: 0, events: {SimEvent.pet});
      // deltaSeconds=0 isolates event effects from decay/drift.
      expect(played.happiness - base.happiness, closeTo(0.15, 1e-9));
      expect(petted.happiness - base.happiness, closeTo(0.10, 1e-9));
    });
  });

  group('circadian', () {
    test('known values at phase shift 0', () {
      expect(circadianOffset(hourOfDay: 0, phaseShiftHours: 0),
          closeTo(0.0, 1e-12));
      expect(circadianOffset(hourOfDay: 6, phaseShiftHours: 0),
          closeTo(1.0, 1e-12));
      expect(circadianOffset(hourOfDay: 12, phaseShiftHours: 0),
          closeTo(0.0, 1e-12));
      expect(circadianOffset(hourOfDay: 18, phaseShiftHours: 0),
          closeTo(-1.0, 1e-12));
    });

    test('phase shift moves the zero crossing', () {
      expect(circadianOffset(hourOfDay: 6, phaseShiftHours: 6),
          closeTo(0.0, 1e-12));
    });

    test('simulator advances circadian offset with age', () {
      final state = _state(ageDays: 0);
      // 6 days + 6 hours of simulated time -> hourOfDay lands on 6 (peak).
      final after = simulator.step(state, deltaSeconds: 6 * 86400 + 6 * 3600);
      expect(after.circadianOffset, closeTo(1.0, 1e-9));
    });

    test('full_scale_hours normalization from manifest', () {
      expect(normalizeTimeSinceInteraction(hours: 12, fullScale: 24), 0.5);
      expect(normalizeTimeSinceInteraction(hours: 48, fullScale: 24), 1.0);
      expect(normalizeTimeSinceInteraction(hours: -1, fullScale: 24), 0.0);
    });
  });

  group('offline catch-up', () {
    test('caps at max_steps_per_boot', () {
      final start = _state(ageDays: 0);
      // 30 days at 60s steps would be 43200 steps; cap is 8640 (= 6 days).
      final after = simulator.catchUp(
        start,
        total: const Duration(days: 30),
        timestepSeconds: 60,
      );
      expect(after.ageDays, closeTo(8640 * 60 / 86400, 1e-9));
    });

    test('short totals simulate fully', () {
      final start = _state(ageDays: 0);
      final after = simulator.catchUp(
        start,
        total: const Duration(hours: 1),
        timestepSeconds: 60,
      );
      expect(after.ageDays, closeTo(1 / 24, 1e-9));
    });

    test('rejects non-positive timestep', () {
      expect(
        () => simulator.catchUp(_state(),
            total: const Duration(hours: 1), timestepSeconds: 0),
        throwsArgumentError,
      );
    });
  });

  group('determinism', () {
    test('same seed produces identical state sequences', () {
      List<PetState> rollout(Rng rng) {
        var state = PetState(
          genome: [for (var i = 0; i < 6; i++) rng.nextDouble()],
          ageDays: rng.nextDouble() * 30,
          hunger: rng.nextDouble(),
          energy: rng.nextDouble(),
          health: 0.5 + rng.nextDouble() * 0.5,
          hygiene: rng.nextDouble(),
          happiness: rng.nextDouble(),
          stress: rng.nextDouble(),
        );
        return [
          for (var i = 0; i < 200; i++)
            state = simulator.step(
              state,
              deltaSeconds: 60,
              events: {SimEvent.values[rng.nextInt(SimEvent.values.length)]},
            ),
        ];
      }

      final a = rollout(Rng(12345));
      final b = rollout(Rng(12345));
      expect(a, b);
    });

    test('different seeds diverge', () {
      final a = Rng(1).nextDouble();
      final b = Rng(2).nextDouble();
      expect(a, isNot(b));
    });

    test('rng seed 0 does not stall', () {
      final rng = Rng(0);
      expect(rng.nextDouble(), isNot(0.0));
      expect(rng.nextUint32(), isNot(0));
    });
  });

  group('decay params validation', () {
    test('missing decay key throws FormatException', () {
      final doc = File('${_repoRoot()}/examples/manifests/basic.yaml')
          .readAsStringSync()
          .replaceAll('base: 0.015', 'baseX: 0.015');
      expect(() => Simulator(parseManifestYaml(doc)), throwsFormatException);
    });
  });
}
