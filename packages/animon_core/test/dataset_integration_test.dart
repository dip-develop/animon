// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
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

Manifest _canonicalManifest() => parseManifestYaml(
    File('${_repoRoot()}/examples/manifests/basic.yaml').readAsStringSync());

/// Mirrors the animon_tools dataset_lint rule set: exactly 26 finite values,
/// x0..x15 in [0,1], x16 in [-1,1], y7/y8 in [0,1], and |sum(y0..y6) - 1|
/// within 1e-3.
void _expectLintClean(List<double> values, {String reason = ''}) {
  expect(values.length, 26, reason: reason);
  for (final value in values) {
    expect(value.isFinite, isTrue, reason: reason);
  }
  for (var i = 0; i <= 15; i++) {
    expect(values[i], inInclusiveRange(0.0, 1.0), reason: '$reason x$i');
  }
  expect(values[16], inInclusiveRange(-1.0, 1.0), reason: '$reason x16');
  final actionSum = values.sublist(17, 24).fold<double>(0, (a, b) => a + b);
  expect((actionSum - 1.0).abs(), lessThanOrEqualTo(1e-3), reason: reason);
  expect(values[24], inInclusiveRange(0.0, 1.0), reason: '$reason y7');
  expect(values[25], inInclusiveRange(0.0, 1.0), reason: '$reason y8');
}

void main() {
  final manifest = _canonicalManifest();
  const labels = HeuristicLabeler();

  late DatasetResult result;

  setUpAll(() {
    final scenarios = [
      for (var i = 0; i < 20; i++) randomScenario(Rng(13 + i), manifest),
    ];
    const builder =
        DatasetBuilder(sampleEverySteps: 5, maxRollouts: 20, rolloutSteps: 20);
    result =
        builder.generate(manifest, scenarios, labels: labels, minSamples: 50);
  });

  group('end-to-end generation', () {
    test('reaches minSamples with a completed result', () {
      expect(result.rows.length, 50);
      expect(result.completed, isTrue);
    });

    test('every row satisfies the dataset_lint rule set', () {
      for (final row in result.rows) {
        _expectLintClean(row.values);
      }
    });
  });

  group('JSONL round-trip', () {
    test('each encoded line re-parses into a lint-clean row', () {
      final jsonl = encodeJsonl(result.rows);
      final lines = const LineSplitter().convert(jsonl);
      expect(lines, hasLength(result.rows.length));
      for (var i = 0; i < lines.length; i++) {
        final map = jsonDecode(lines[i]) as Map<String, dynamic>;
        expect(map.keys.toSet(), datasetRowColumns.toSet());
        final values = [
          for (final column in datasetRowColumns)
            (map[column] as num).toDouble(),
        ];
        _expectLintClean(values, reason: 'line $i');
      }
    });
  });

  group('train/val split', () {
    test('partitions rows per the manifest train_val_split', () {
      final split = manifest.dataset.trainValSplit;
      expect(result.trainCount, (split.first * result.rows.length).floor());
      expect(result.trainCount, greaterThan(0));
      expect(result.rows.length - result.trainCount, greaterThan(0));
      final train = result.rows.sublist(0, result.trainCount);
      final validation = result.rows.sublist(result.trainCount);
      expect([...train, ...validation], result.rows);
    });
  });
}
