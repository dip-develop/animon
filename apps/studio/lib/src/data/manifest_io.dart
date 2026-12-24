// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;

/// Reads and writes manifest YAML from disk or the bundled asset presets.
///
/// [directory], when set, anchors relative paths (e.g. the app-support
/// directory chosen by the caller); absolute paths are used as-is.
class ManifestIo {
  const ManifestIo({this.directory, this.assetPrefix = 'assets/presets/'});

  final String? directory;
  final String assetPrefix;

  /// Reads YAML at [path]; null when the file does not exist.
  Future<String?> read(String path) async {
    final file = File(_resolve(path));
    if (!await file.exists()) return null;
    return file.readAsString();
  }

  /// Writes [yaml] to [path], creating parent directories as needed.
  Future<void> write(String path, String yaml) async {
    final file = File(_resolve(path));
    await file.create(recursive: true);
    await file.writeAsString(yaml);
  }

  /// Loads a bundled preset asset by name (e.g. `default_manifest.yaml`).
  Future<String> loadAsset(String assetName) =>
      rootBundle.loadString('$assetPrefix$assetName');

  String _resolve(String path) {
    final dir = directory;
    if (dir == null || File(path).isAbsolute) return path;
    return '$dir/$path';
  }
}
