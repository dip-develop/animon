// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

/// Column names in schema order: 17 inputs (x0..x16) then 9 outputs (y0..y8).
const List<String> datasetRowColumns = [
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

/// One dataset row: exactly 26 finite doubles in schema order, matching
/// schemas/dataset.schema.json. Indices 0..15 are normalized inputs x0..x15
/// (range [0,1]), index 16 is the circadian offset x16 (range [-1,1]);
/// indices 17..23 are softmax-head outputs y0..y6 (summing to 1 within 1e-3),
/// indices 24..25 are sigmoid outputs y7..y8 (range [0,1]).
class DatasetRow {
  /// Creates a row from [values], which must contain exactly 26 finite
  /// doubles in column order. Throws [ArgumentError] otherwise.
  DatasetRow(this.values) {
    if (values.length != datasetRowColumns.length) {
      throw ArgumentError.value(
        values.length,
        'values',
        'expected ${datasetRowColumns.length} columns',
      );
    }
    for (final value in values) {
      if (!value.isFinite) {
        throw ArgumentError.value(value, 'values', 'must be finite');
      }
    }
  }

  /// Column values: index 0..16 = x0..x16, index 17..25 = y0..y8.
  final List<double> values;

  /// Maps column names to values in schema order.
  Map<String, double> toMap() {
    return {
      for (var i = 0; i < datasetRowColumns.length; i++)
        datasetRowColumns[i]: values[i],
    };
  }

  /// Compact single-line JSON object with finite numbers only.
  String toJsonLine() => jsonEncode(toMap());

  /// Builds a row from 17 inputs followed by 9 labels (17 + 9 = 26 columns).
  static DatasetRow fromInputAndLabels(
    List<double> inputs17,
    List<double> labels9,
  ) {
    if (inputs17.length != 17) {
      throw ArgumentError.value(inputs17.length, 'inputs17', 'expected 17');
    }
    if (labels9.length != 9) {
      throw ArgumentError.value(labels9.length, 'labels9', 'expected 9');
    }
    return DatasetRow([...inputs17, ...labels9]);
  }
}
