// SPDX-License-Identifier: Apache-2.0

import 'package:animon_core/animon_core.dart';

/// Runs a short simulation preview for curve plotting in the studio.
abstract class RunSimulationPreview {
  /// TODO: drive animon_core's Simulator over [duration] sim seconds with
  /// [timestepSeconds], collecting state samples per step into curves.
  Future<List<SimulationSample>> call(Manifest manifest,
      {required double timestepSeconds, required double duration});
}

/// One sampled point of a preview curve (placeholder until the simulator lands).
class SimulationSample {
  const SimulationSample({required this.step, required this.values});

  final int step;
  final Map<String, double> values;
}
