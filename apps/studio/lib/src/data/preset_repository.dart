// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/services.dart' show rootBundle;

/// Loads preset manifests bundled under `assets/presets/`.
class PresetRepository {
  const PresetRepository();

  /// TODO: parse each YAML into animon_core's Manifest once the parser lands;
  /// for now return an empty list so the UI stays navigable.
  Future<List<String>> listPresets() async {
    try {
      await rootBundle.loadString('assets/presets/default_manifest.yaml');
    } catch (_) {
      // Asset missing in a bare test environment; treat as no presets.
    }
    return const [];
  }

  /// TODO: load and parse `assets/presets/<id>.yaml`.
  Future<String?> loadPreset(String id) async {
    return null;
  }
}
