// SPDX-License-Identifier: Apache-2.0

import 'dart:math' as math;

/// Circadian helpers driven by manifest input specs (no hardcoded constants).

/// Reads `phase_shift_hours` from the sinusoid normalization params of the
/// `circadian_offset` input spec; defaults to 0 when absent.
double circadianPhaseShiftHours(Map<String, Object?> inputParams) {
  final raw = inputParams['phase_shift_hours'];
  return raw is num ? raw.toDouble() : 0.0;
}

/// sin(2*pi*(hourOfDay - phaseShift) / 24), the formula declared by the
/// manifest's sinusoid normalization for `circadian_offset`. Result is in
/// [-1, 1] by construction.
double circadianOffset({
  required double hourOfDay,
  required double phaseShiftHours,
}) {
  final angle = 2 * math.pi * (hourOfDay - phaseShiftHours) / 24.0;
  return math.sin(angle);
}

/// Reads `full_scale_hours` from the linear normalization params of the
/// `time_since_interaction` input spec; defaults to 24 when absent.
double fullScaleHours(Map<String, Object?> inputParams) {
  final raw = inputParams['full_scale_hours'];
  return raw is num && raw > 0 ? raw.toDouble() : 24.0;
}

/// Normalizes elapsed hours since the last interaction with the manifest's
/// linear full scale, clamped to [0, 1].
double normalizeTimeSinceInteraction(
    {required double hours, required double fullScale}) {
  final v = hours / fullScale;
  return v < 0 ? 0.0 : (v > 1 ? 1.0 : v);
}
