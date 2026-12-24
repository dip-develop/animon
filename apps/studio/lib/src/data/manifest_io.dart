// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

/// Reads and writes manifest YAML files on disk.
class ManifestIo {
  const ManifestIo();

  /// TODO: read the file and hand it to animon_core's Manifest parser.
  Future<String?> read(String path) async {
    final file = File(path);
    if (!await file.exists()) return null;
    return file.readAsString();
  }

  /// TODO: serialize the edited manifest back to YAML preserving comments where possible.
  Future<void> write(String path, String yaml) async {
    final file = File(path);
    await file.create(recursive: true);
    await file.writeAsString(yaml);
  }
}
