// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:animon_core/animon_core.dart';
import 'package:test/test.dart';

String _repoRoot() {
  var dir = Directory.current;
  while (!Directory('${dir.path}/examples').existsSync()) {
    final parent = dir.parent;
    if (parent.path == dir.path) {
      throw StateError('Could not locate repo root from ${Directory.current}');
    }
    dir = parent;
  }
  return dir.path;
}

void main() {
  group('manifestToYaml round-trip', () {
    test('parse(toYaml(m)) == m for examples/manifests/basic.yaml', () {
      final source = File('${_repoRoot()}/examples/manifests/basic.yaml')
          .readAsStringSync();
      final manifest = parseManifestYaml(source);

      final yaml = manifest.toYaml();
      final reparsed = parseManifestYaml(yaml);

      expect(reparsed, manifest);
      expect(validateManifest(reparsed).issues, isEmpty);
    });

    test('preserves int-typed fields as integers (loader rejects doubles)', () {
      final source = File('${_repoRoot()}/examples/manifests/basic.yaml')
          .readAsStringSync();
      final yaml = parseManifestYaml(source).toYaml();

      expect(yaml, contains('timestep_seconds: 60\n'));
      expect(yaml, contains('input_size: 17\n'));
      expect(yaml, isNot(contains('timestep_seconds: 60.0')));
    });

    test('quotes strings that would otherwise parse as numbers or booleans',
        () {
      final source = File('${_repoRoot()}/examples/manifests/basic.yaml')
          .readAsStringSync();
      final yaml = parseManifestYaml(source).toYaml();

      expect(yaml, contains("schema_version: '1.0.0'"));
      expect(parseManifestYaml(yaml).schemaVersion, '1.0.0');
    });

    test('round-trips a manifest with null optional fields omitted', () {
      final source = File('${_repoRoot()}/examples/manifests/basic.yaml')
          .readAsStringSync();
      final yaml = parseManifestYaml(source).toYaml();

      expect(yaml, isNot(contains('manifest_id')));
      expect(yaml, isNot(contains('description:')));
    });
  });
}
