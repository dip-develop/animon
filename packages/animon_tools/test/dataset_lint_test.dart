// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:animon_tools/animon_tools.dart';
import 'package:test/test.dart';

void main() {
  String repoFile(String relative) {
    var root = Directory.current;
    while (!Directory('${root.path}/examples').existsSync()) {
      root = root.parent;
    }
    return '${root.path}/$relative';
  }

  test('tiny_sample.jsonl passes', () {
    final errors = lintDatasetJsonLines(
        File(repoFile('examples/datasets/tiny_sample.jsonl'))
            .readAsStringSync());
    expect(errors, isEmpty, reason: errors.join('\n'));
  });

  test('corrupted row reports line numbers and reasons', () {
    const content = '''
{"x0": 0.1, "x1": 0.2, "x2": 0.3, "x3": 0.4, "x4": 0.5, "x5": 0.6, "x6": 0.7, "x7": 0.8, "x8": 0.1, "x9": 0.2, "x10": 0.3, "x11": 0.4, "x12": 0.5, "x13": 0.6, "x14": 0.7, "x15": 0.8, "x16": 0.9, "y0": 0.15, "y1": 0.15, "y2": 0.15, "y3": 0.15, "y4": 0.15, "y5": 0.15, "y6": 0.1, "y7": 0.5, "y8": 0.5}
{"x0": 1.5, "x1": 0.2, "x2": 0.3, "x3": 0.4, "x4": 0.5, "x5": 0.6, "x6": 0.7, "x7": 0.8, "x8": 0.1, "x9": 0.2, "x10": 0.3, "x11": 0.4, "x12": 0.5, "x13": 0.6, "x14": 0.7, "x15": 0.8, "x16": -2.0, "y0": 0.2, "y1": 0.2, "y2": 0.2, "y3": 0.2, "y4": 0.2, "y5": 0.2, "y6": 0.5, "y7": 1.5, "y8": 0.5}
{"x0": "abc", "x1": 0.2}
''';
    final errors = lintDatasetJsonLines(content);
    expect(errors.where((e) => e.startsWith('line 1:')), isEmpty,
        reason: 'first row is valid');
    expect(errors.where((e) => e.startsWith('line 2:')), hasLength(4));
    expect(
        errors.any((e) => e == 'line 2: x0: 1.5 out of range [0.0, 1]'), isTrue,
        reason: errors.join('\n'));
    expect(errors.any((e) => e == 'line 2: x16: -2.0 out of range [-1.0, 1]'),
        isTrue);
    expect(
        errors.any((e) => e == 'line 2: y7: 1.5 out of range [0, 1]'), isTrue);
    expect(
        errors.any((e) => e.startsWith('line 2: y0..y6 sum to 1.7')), isTrue);
    expect(errors.where((e) => e.startsWith('line 3:')), isNotEmpty);
    expect(
        errors.any((e) => e.startsWith('line 3:') && e.contains('x2')), isTrue);
  });

  test('invalid JSON is reported with the line number', () {
    final errors = lintDatasetJsonLines('{not json\n');
    expect(errors, hasLength(1));
    expect(errors.single, startsWith('line 1: invalid JSON'));
  });

  test('softmax tolerance boundary passes at exactly 1e-3', () {
    // y-sum of 1.001 is within tolerance; build a minimal valid-ish row.
    final row = <String, Object?>{for (final c in datasetInputColumns) c: 0.5};
    row['y0'] = 0.2;
    row['y1'] = 0.2;
    row['y2'] = 0.2;
    row['y3'] = 0.2;
    row['y4'] = 0.2;
    row['y5'] = 0.2;
    row['y6'] = 1.001 - 1.2; // sum exactly 1.001
    row['y7'] = 0.5;
    row['y8'] = 0.5;
    expect(lintDatasetRow(row), isEmpty);
  });

  test('csv lint checks header and rows', () {
    final header = [...datasetInputColumns, ...datasetOutputColumns].join(',');
    final content = '$header\n'
        '0.1,0.2,0.3,0.4,0.5,0.6,0.7,0.8,0.1,0.2,0.3,0.4,0.5,0.6,0.7,0.8,0.9,0.15,0.15,0.15,0.15,0.15,0.15,0.1,0.5,0.5\n'
        'bad,row\n';
    final errors = lintDatasetCsv(content);
    // Line 2 is valid; the malformed row is line 3.
    expect(errors.where((e) => e.startsWith('line 2:')), isEmpty,
        reason: errors.join('\n'));
    expect(errors.any((e) => e.startsWith('line 3:')), isTrue,
        reason: errors.join('\n'));
    expect(lintDatasetCsv('$header\n'), isEmpty);
  });
}
