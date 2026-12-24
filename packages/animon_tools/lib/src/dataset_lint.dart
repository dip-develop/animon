// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

/// Row-level dataset validation mirroring schemas/dataset.schema.json:
/// 17 normalized inputs (x0..x16) then 9 outputs (y0..y8), in manifest index
/// order. One error string per violation, prefixed with the 1-based line
/// number so CLI output points at the offending row.
const List<String> datasetInputColumns = [
  'x0',
  'x1',
  'x2',
  'x3',
  'x4',
  'x5',
  'x6',
  'x7',
  'x8',
  'x9',
  'x10',
  'x11',
  'x12',
  'x13',
  'x14',
  'x15',
  'x16',
];

const List<String> datasetOutputColumns = [
  'y0',
  'y1',
  'y2',
  'y3',
  'y4',
  'y5',
  'y6',
  'y7',
  'y8',
];

/// Softmax head outputs (y0..y6) must sum to 1 within this tolerance.
const double datasetSoftmaxTolerance = 1e-3;

/// Lints one parsed row (column name -> raw value). Returns errors without
/// line prefixes; [lintDatasetLines] adds them.
List<String> lintDatasetRow(Map<String, Object?> row) {
  final errors = <String>[];

  double? column(String name) {
    if (!row.containsKey(name)) {
      errors.add('missing column $name');
      return null;
    }
    final value = row[name];
    if (value is! num) {
      errors.add('$name: expected a number, got ${value.runtimeType}');
      return null;
    }
    final doubleValue = value.toDouble();
    if (doubleValue.isNaN || doubleValue.isInfinite) {
      errors.add('$name: must be finite');
      return null;
    }
    return doubleValue;
  }

  // x0..x15 are [0,1]; x16 (circadian_offset) is [-1,1].
  for (final name in datasetInputColumns) {
    final value = column(name);
    if (value == null) continue;
    final lo = name == 'x16' ? -1.0 : 0.0;
    if (value < lo || value > 1.0) {
      errors.add('$name: $value out of range [$lo, 1]');
    }
  }

  // y7..y8 are sigmoid outputs in [0,1].
  for (final name in ['y7', 'y8']) {
    final value = column(name);
    if (value == null) continue;
    if (value < 0.0 || value > 1.0) {
      errors.add('$name: $value out of range [0, 1]');
    }
  }

  // y0..y6 form a softmax head and must sum to 1.
  var softmaxSum = 0.0;
  var allPresent = true;
  for (final name in datasetOutputColumns.sublist(0, 7)) {
    final value = column(name);
    if (value == null) {
      allPresent = false;
      continue;
    }
    softmaxSum += value;
  }
  if (allPresent && (softmaxSum - 1.0).abs() > datasetSoftmaxTolerance) {
    errors.add('y0..y6 sum to $softmaxSum, expected 1.0 '
        '(±$datasetSoftmaxTolerance)');
  }

  return errors;
}

/// Lints newline-delimited JSON rows. Blank lines are skipped. Returns errors
/// prefixed with the 1-based line number.
List<String> lintDatasetJsonLines(String content) {
  final errors = <String>[];
  final lines = content.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty) continue;
    final Map<String, Object?> row;
    try {
      final decoded = jsonDecode(line);
      if (decoded is! Map<String, Object?>) {
        errors.add('line ${i + 1}: row must be a JSON object');
        continue;
      }
      row = decoded;
    } on FormatException catch (e) {
      errors.add('line ${i + 1}: invalid JSON (${e.message})');
      continue;
    }
    for (final error in lintDatasetRow(row)) {
      errors.add('line ${i + 1}: $error');
    }
  }
  return errors;
}

/// Lints CSV content: the first line is the header with column names, later
/// lines are rows. Returns errors prefixed with the 1-based line number.
List<String> lintDatasetCsv(String content) {
  final errors = <String>[];
  final lines = content.split('\n');
  if (lines.isEmpty || lines.first.trim().isEmpty) {
    return ['line 1: missing CSV header'];
  }
  final header = lines.first.split(',').map((c) => c.trim()).toList();
  for (final name in [...datasetInputColumns, ...datasetOutputColumns]) {
    if (!header.contains(name)) {
      errors.add('line 1: missing column $name');
    }
  }
  for (var i = 1; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty) continue;
    final cells = line.split(',');
    if (cells.length != header.length) {
      errors.add('line ${i + 1}: expected ${header.length} columns, '
          'got ${cells.length}');
      continue;
    }
    final row = <String, Object?>{};
    for (var c = 0; c < header.length; c++) {
      final cell = cells[c].trim();
      row[header[c]] = double.tryParse(cell) ?? cell;
    }
    for (final error in lintDatasetRow(row)) {
      errors.add('line ${i + 1}: $error');
    }
  }
  return errors;
}
