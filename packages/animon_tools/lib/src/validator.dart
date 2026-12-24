// SPDX-License-Identifier: Apache-2.0

import 'package:animon_core/animon_core.dart' as core;
import 'package:yaml/yaml.dart';

/// Validates a manifest YAML document and returns a list of human-readable
/// errors. An empty list means the manifest is valid. Delegates parsing and
/// semantic checks to animon_core so there is a single implementation.
List<String> validateManifestYaml(String yamlText) {
  final dynamic doc;
  try {
    doc = loadYaml(yamlText);
  } on YamlException catch (e) {
    return ['YAML parse error: ${e.message}'];
  }
  if (doc is! Map) {
    return ['Manifest root must be a mapping'];
  }
  return validateManifest(doc);
}

/// Validates an already-parsed manifest map. Returns human-readable errors;
/// empty list means valid.
List<String> validateManifest(Map<dynamic, dynamic> doc) {
  final core.Manifest manifest;
  try {
    manifest = core.manifestFromMap(doc);
  } on core.ParseManifestException catch (e) {
    return [e.message];
  }
  return [
    for (final issue in core.validateManifest(manifest).issues) '$issue',
  ];
}
