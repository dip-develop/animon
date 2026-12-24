// SPDX-License-Identifier: Apache-2.0

import 'package:animon_core/animon_core.dart';

import 'manifest_io.dart';

/// Preset identifiers bundled under `assets/presets/`. Flutter cannot
/// enumerate assets at runtime, so this registry mirrors the directory;
/// add an entry whenever a new preset asset ships.
const List<String> kBundledPresetIds = ['default_manifest'];

/// Loads preset manifests bundled under `assets/presets/` and parses them
/// with animon_core's manifest loader.
class PresetRepository {
  const PresetRepository({ManifestIo? io}) : _io = io ?? const ManifestIo();

  final ManifestIo _io;

  Future<List<String>> listPresets() async => kBundledPresetIds;

  /// Loads and parses `assets/presets/<id>.yaml`. Throws
  /// [ParseManifestException] on malformed YAML or a missing asset bundle.
  Future<Manifest> loadPreset(String id) async {
    final source = await _io.loadAsset('$id.yaml');
    return parseManifestYaml(source);
  }
}
