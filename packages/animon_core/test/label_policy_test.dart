// SPDX-License-Identifier: Apache-2.0

import 'package:test/test.dart';
import 'package:animon_core/animon_core.dart';

const _base = PetState(genome: [0.5, 0.5, 0.5, 0.5, 0.5, 0.5], ageDays: 3);

/// Every state the battery exercises, built via copyWith so clamping applies.
List<PetState> _battery() => [
      _base,
      const PetState(genome: [], ageDays: 0),
      _base.copyWith(
        hunger: 1,
        energy: 1,
        health: 1,
        hygiene: 1,
        happiness: 1,
        stress: 0,
        discipline: 1,
        trust: 1,
        timeSinceInteraction: 0,
      ),
      _base.copyWith(
        hunger: 0,
        energy: 0,
        health: 0,
        hygiene: 0,
        happiness: 0,
        stress: 1,
        discipline: 0,
        trust: 0,
        timeSinceInteraction: 1,
      ),
      _base.copyWith(hunger: 2),
      _base.copyWith(hunger: -1),
      _base.copyWith(stress: 5),
      _base.copyWith(energy: -3),
      _base.copyWith(happiness: 99),
      _base.copyWith(timeSinceInteraction: 4),
      _base.copyWith(circadianOffset: 1, hunger: 0.9, hygiene: 0.1),
      _base.copyWith(circadianOffset: -1, stress: 1, energy: 0),
      _base.copyWith(ageDays: -5),
    ];

void main() {
  const labeler = HeuristicLabeler();

  group('invariants', () {
    test('returns exactly 9 finite values in [0,1] for every state', () {
      for (final state in _battery()) {
        final labels = labeler.labelFor(state);
        expect(labels, hasLength(9));
        for (final y in labels) {
          expect(y.isFinite, isTrue);
          expect(y, inInclusiveRange(0, 1));
        }
      }
    });

    test('y0..y6 sum to 1 within 1e-3 for every state', () {
      for (final state in _battery()) {
        final labels = labeler.labelFor(state);
        final sum = labels.take(7).fold<double>(0, (a, b) => a + b);
        expect(sum, closeTo(1.0, 1e-3), reason: 'state $state');
      }
    });

    test('is deterministic across calls', () {
      for (final state in _battery()) {
        expect(labeler.labelFor(state), equals(labeler.labelFor(state)));
      }
    });
  });

  group('semantics', () {
    test('feed dominates when hunger is maximal and other needs are fine', () {
      final hungry = _base.copyWith(
        hunger: 1,
        energy: 1,
        hygiene: 1,
        happiness: 1,
        stress: 0,
        discipline: 1,
        trust: 1,
        timeSinceInteraction: 0,
      );
      final labels = labeler.labelFor(hungry);
      expect(labels[0], greaterThan(labels[3]));
      expect(labels[0], greaterThan(labels[5]));
    });

    test('clean dominates when hygiene is zero', () {
      final dirty = _base.copyWith(
        hunger: 0,
        energy: 1,
        hygiene: 0,
        happiness: 1,
        stress: 0,
        discipline: 1,
        trust: 1,
        timeSinceInteraction: 0,
      );
      final labels = labeler.labelFor(dirty);
      expect(labels[3], greaterThan(labels[0]));
      expect(labels[3], greaterThan(labels[5]));
    });

    test('soothe dominates when stress is maximal', () {
      final stressed = _base.copyWith(
        hunger: 0,
        energy: 1,
        hygiene: 1,
        happiness: 1,
        stress: 1,
        discipline: 1,
        trust: 1,
        timeSinceInteraction: 0,
      );
      final labels = labeler.labelFor(stressed);
      expect(labels[5], greaterThan(labels[0]));
    });

    test('urgency tracks the largest need signal', () {
      final urgent = _base.copyWith(hunger: 1, stress: 0.2);
      expect(labeler.labelFor(urgent)[7], closeTo(1.0, 1e-9));

      final calm =
          _base.copyWith(hunger: 0, stress: 0, timeSinceInteraction: 0);
      expect(labeler.labelFor(calm)[7], closeTo(0.0, 1e-9));
    });

    test('mood valence is high when happy and calm, low when unhappy', () {
      final good = _base.copyWith(happiness: 1, stress: 0);
      expect(labeler.labelFor(good)[8], closeTo(1.0, 1e-9));

      final bad = _base.copyWith(happiness: 0, stress: 1);
      expect(labeler.labelFor(bad)[8], closeTo(0.0, 1e-9));
    });
  });
}
