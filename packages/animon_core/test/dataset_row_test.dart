// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:test/test.dart';
import 'package:animon_core/animon_core.dart';

const _schemaColumns = [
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

List<double> _rowValues() => List.generate(26, (i) => i / 100.0);

void main() {
  group('DatasetRow constructor', () {
    test('accepts exactly 26 finite values', () {
      final row = DatasetRow(_rowValues());
      expect(row.values, _rowValues());
    });

    test('rejects wrong lengths with ArgumentError', () {
      expect(() => DatasetRow(List.filled(25, 0.0)), throwsArgumentError);
      expect(() => DatasetRow(List.filled(27, 0.0)), throwsArgumentError);
      expect(() => DatasetRow(const []), throwsArgumentError);
    });

    test('rejects non-finite values with ArgumentError', () {
      final nan = List<double>.from(_rowValues())..[3] = double.nan;
      expect(() => DatasetRow(nan), throwsArgumentError);
      final inf = List<double>.from(_rowValues())..[25] = double.infinity;
      expect(() => DatasetRow(inf), throwsArgumentError);
    });
  });

  group('DatasetRow serialization', () {
    test('toMap keys match the schema column list in order', () {
      final map = DatasetRow(_rowValues()).toMap();
      expect(map.keys.toList(), _schemaColumns);
      expect(map.values.toList(), _rowValues());
    });

    test('toJsonLine round-trips through jsonDecode with identical values', () {
      final row = DatasetRow(_rowValues());
      final decoded = jsonDecode(row.toJsonLine()) as Map<String, Object?>;
      expect(decoded.keys.toList(), _schemaColumns);
      for (final name in _schemaColumns) {
        expect(decoded[name], row.toMap()[name]);
      }
    });

    test('toJsonLine keeps special finite values exact', () {
      final values = List<double>.from(_rowValues())
        ..[16] = -1.0
        ..[24] = 0.0
        ..[25] = 1.0;
      final decoded = jsonDecode(DatasetRow(values).toJsonLine());
      expect((decoded as Map<String, Object?>)['x16'], -1.0);
    });
  });

  group('DatasetRow.fromInputAndLabels', () {
    test('concatenates 17 inputs and 9 labels into 26 columns in order', () {
      final inputs = List.generate(17, (i) => i.toDouble());
      final labels = List.generate(9, (i) => (i + 10).toDouble());
      final row = DatasetRow.fromInputAndLabels(inputs, labels);
      expect(row.values, [...inputs, ...labels]);
    });

    test('rejects wrong input or label counts with ArgumentError', () {
      final inputs = List<double>.filled(17, 0.5);
      final labels = List<double>.filled(9, 0.1);
      expect(
        () => DatasetRow.fromInputAndLabels(List.filled(16, 0.0), labels),
        throwsArgumentError,
      );
      expect(
        () => DatasetRow.fromInputAndLabels(inputs, List.filled(8, 0.0)),
        throwsArgumentError,
      );
    });

    test('propagates non-finite values as ArgumentError', () {
      final inputs = List<double>.filled(17, 0.5)..[0] = double.infinity;
      expect(
        () => DatasetRow.fromInputAndLabels(inputs, List.filled(9, 0.1)),
        throwsArgumentError,
      );
    });
  });
}
