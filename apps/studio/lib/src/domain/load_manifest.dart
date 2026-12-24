// SPDX-License-Identifier: Apache-2.0

import 'package:animon_core/animon_core.dart';

/// Loads and validates a manifest YAML from disk.
abstract class LoadManifest {
  /// TODO: parse the file with animon_core's Manifest parser and validate it
  /// against schemas/manifest.schema.json; return the typed [Manifest].
  Future<Manifest> call(String path);
}
