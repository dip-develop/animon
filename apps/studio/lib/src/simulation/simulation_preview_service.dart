// SPDX-License-Identifier: Apache-2.0

import 'package:animon_core/animon_core.dart';

import '../domain/run_simulation_preview.dart';

/// Bridge between Studio and `packages/animon_core`.
///
/// The presentation layer never touches animon_core directly; it goes through
/// this service so the core package stays swappable (e.g. a WASM build for
/// web) and previews can be mocked in tests.
abstract class SimulationPreviewService {
  /// TODO: delegate to animon_core's Simulator once decay parameters are
  /// parsed; return an empty placeholder until then.
  Future<List<SimulationSample>> preview(Manifest manifest,
      {required double timestepSeconds, required double duration});
}

/// Placeholder implementation returning no samples.
class StubSimulationPreviewService implements SimulationPreviewService {
  const StubSimulationPreviewService();

  @override
  Future<List<SimulationSample>> preview(Manifest manifest,
      {required double timestepSeconds, required double duration}) async {
    // TODO: replace with real Simulator rollouts from animon_core.
    return const [];
  }
}
