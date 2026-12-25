// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

import 'package:animon_core/src/model/pet_state.dart';

/// Produces the 9 target labels (y0..y8) for a dataset row, in schema order
/// defined by schemas/dataset.schema.json.
abstract class LabelPolicy {
  /// Returns exactly 9 finite doubles: y0..y6 softmax action probabilities
  /// summing to 1 within 1e-3, then y7 urgency and y8 mood valence in [0, 1].
  List<double> labelFor(PetState state);
}

/// Deterministic need-driven labeler used as the weak-supervision source for
/// dataset generation (issue #13).
///
/// Action scores are weighted needs, passed through a softmax with fixed
/// temperature [kTemperature] = 1.0:
///   feed             = hunger
///   play             = 0.5 * (1 - energy) + 0.5 * (1 - happiness)
///   sleep            = 1 - energy
///   clean            = 1 - hygiene
///   discipline_check = 0.5 * (1 - discipline) + 0.5 * (1 - trust)
///   soothe           = stress
///   idle             = [kIdleFloor] baseline floor
///
/// `PetState` has no dedicated sleep, discipline-check or idle field, so those
/// heads are derived from the nearest available signals as listed above.
///
/// Outputs:
///   y7 urgency        = clamp01(max(hunger, stress, timeSinceInteraction))
///   y8 mood_valence   = clamp01(0.5 + 0.5 * (happiness - stress))
class HeuristicLabeler implements LabelPolicy {
  const HeuristicLabeler();

  /// Fixed softmax temperature; changing it changes dataset semantics.
  static const double kTemperature = 1.0;

  /// Baseline probability floor for the idle head.
  static const double kIdleFloor = 0.2;

  @override
  List<double> labelFor(PetState state) {
    final scores = [
      state.hunger,
      0.5 * (1 - state.energy) + 0.5 * (1 - state.happiness),
      1 - state.energy,
      1 - state.hygiene,
      0.5 * (1 - state.discipline) + 0.5 * (1 - state.trust),
      state.stress,
      kIdleFloor,
    ];
    final actions = _softmax(scores);
    return [
      ...actions,
      _clamp01(_max3(state.hunger, state.stress, state.timeSinceInteraction)),
      _clamp01(0.5 + 0.5 * (state.happiness - state.stress)),
    ];
  }

  List<double> _softmax(List<double> scores) {
    final maxScore = scores.reduce(_max);
    final exps = [for (final s in scores) math.exp(s - maxScore)];
    final sum = exps.fold<double>(0, (a, b) => a + b);
    final probs = [for (final e in exps) e / sum];

    // Explicit renormalization keeps float accumulation drift well inside the
    // 1e-3 tolerance; if it still exceeds half of that, absorb the residual
    // into the largest probability.
    var total = probs.fold<double>(0, (a, b) => a + b);
    if ((total - 1).abs() > 5e-4) {
      final largest = probs.indexOf(probs.reduce(_max));
      probs[largest] += 1 - total;
      total = probs.fold<double>(0, (a, b) => a + b);
    }
    return probs;
  }

  static double _clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

  static double _max(double a, double b) => a > b ? a : b;

  static double _max3(double a, double b, double c) => _max(_max(a, b), c);
}
