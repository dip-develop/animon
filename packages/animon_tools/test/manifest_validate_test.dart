// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';
import 'package:animon_tools/animon_tools.dart';

void main() {
  final manifestPath =
      File('../../examples/manifests/basic.yaml').absolute.path;

  Map<dynamic, dynamic> loadManifest() => Map<dynamic, dynamic>.from(
      loadYaml(File(manifestPath).readAsStringSync()) as Map);

  test('canonical example manifest validates', () {
    final errors = validateManifestYaml(File(manifestPath).readAsStringSync());
    expect(errors, isEmpty, reason: errors.join('\n'));
  });

  test('missing required section is reported', () {
    final doc = loadManifest();
    doc.remove('simulation');
    final errors = validateManifest(doc);
    expect(errors, contains('Missing top-level key: simulation'));
  });

  test('duplicate input index is reported', () {
    final doc = loadManifest();
    final inputs =
        (doc['inputs'] as List).map((e) => Map.of(e as Map)).toList();
    inputs[1]['index'] = 0; // collide with species_id
    doc['inputs'] = inputs;
    final errors = validateManifest(doc);
    expect(errors, contains('inputs[1].index: duplicate input index 0'));
  });

  test('head sizes not summing to 9 are reported', () {
    final doc = loadManifest();
    final model = Map.of(doc['model'] as Map);
    final heads =
        (model['heads'] as List).map((e) => Map.of(e as Map)).toList();
    heads[0]['size'] = 6;
    model['heads'] = heads;
    doc['model'] = model;
    final errors = validateManifest(doc);
    expect(errors, contains('model.heads: head sizes must sum to 9 (got 8)'));
  });
}
