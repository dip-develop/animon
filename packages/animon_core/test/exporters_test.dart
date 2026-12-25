// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';
import 'dart:typed_data';

import 'package:animon_core/animon_core.dart';
import 'package:test/test.dart';

const _columns = datasetRowColumns;

/// Rows built straight from [HeuristicLabeler] so the y0..y6 heads are real
/// softmax outputs (summing to 1) rather than hand-picked numbers.
List<DatasetRow> _labelerRows() {
  const labeler = HeuristicLabeler();
  const lifespanDays = 30;
  return [
    PetState(genome: [0.1, 0.9, 0.2, 0.8, 0.3, 0.7], ageDays: 3),
    PetState(
      genome: [0.5, 0.5, 0.5, 0.5, 0.5, 0.5],
      ageDays: 12,
      hunger: 0.9,
      energy: 0.1,
      stress: 0.8,
      circadianOffset: -0.75,
    ),
    PetState(
      genome: [0.0, 1.0, 0.0, 1.0, 0.0, 1.0],
      ageDays: 29,
      hygiene: 0.05,
      trust: 0.95,
      timeSinceInteraction: 1.0,
      circadianOffset: 1.0,
    ),
  ].map((state) {
    return DatasetRow.fromInputAndLabels(
      state.toInputVector(lifespanDays),
      labeler.labelFor(state),
    );
  }).toList();
}

DatasetRow _handmadeRow() => DatasetRow(List.generate(26, (i) {
      // Spread across the full schema range, including a negative x16 and a
      // tiny double whose CSV rendering uses scientific notation.
      if (i == 16) return -0.375;
      if (i == 24) return 1e-7;
      return (i % 17) / 16.0;
    }));

List<double> _decodeRow(Uint8List bytes, int rowIndex) {
  final view = ByteData.sublistView(
    bytes,
    16 + rowIndex * 104,
    16 + (rowIndex + 1) * 104,
  );
  return [for (var i = 0; i < 26; i++) view.getFloat32(i * 4, Endian.little)];
}

void main() {
  final rows = [..._labelerRows(), _handmadeRow()];

  group('encodeJsonl', () {
    test('emits one newline-terminated object per row with schema keys', () {
      final text = encodeJsonl(rows);
      final lines = text.split('\n');
      expect(lines.last, isEmpty);
      expect(lines.length - 1, rows.length);

      for (var i = 0; i < rows.length; i++) {
        expect(lines[i], endsWith('}'));
        final decoded = jsonDecode(lines[i]) as Map<String, Object?>;
        expect(decoded.keys.toList(), _columns);
        for (var c = 0; c < _columns.length; c++) {
          expect(decoded[_columns[c]], rows[i].values[c]);
        }
      }
    });

    test('empty input encodes to the empty string', () {
      expect(encodeJsonl(const []), isEmpty);
    });
  });

  group('encodeCsv', () {
    test('header lists all 26 columns in schema order', () {
      final lines = encodeCsv(rows).split('\n');
      expect(lines.first.split(','), _columns);
      expect(lines.length - 1, rows.length + 1);
    });

    test('data rows round-trip to bit-identical doubles', () {
      final lines = encodeCsv(rows).split('\n');
      for (var i = 0; i < rows.length; i++) {
        final cells = lines[i + 1].split(',');
        expect(cells.length, 26);
        final parsed = [for (final cell in cells) double.parse(cell)];
        expect(parsed, rows[i].values);
      }
    });

    test('empty input keeps the header line', () {
      expect(encodeCsv(const []), '${_columns.join(',')}\n');
    });
  });

  group('encodeBinary', () {
    test('writes the ANDS header with version and row count', () {
      final bytes = encodeBinary(rows);
      expect(bytes.length, 16 + rows.length * 104);
      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'ANDS');

      final header = ByteData.sublistView(bytes, 0, 16);
      expect(header.getUint32(4, Endian.little), 1);
      expect(header.getUint64(8, Endian.little), rows.length);
    });

    test('decodes rows back to float32-rounded values', () {
      final bytes = encodeBinary(rows);
      for (var r = 0; r < rows.length; r++) {
        final decoded = _decodeRow(bytes, r);
        for (var c = 0; c < 26; c++) {
          final original = rows[r].values[c];
          expect(
            decoded[c],
            closeTo(original, 1e-7 + original.abs() * 1e-6),
            reason: 'row $r column ${_columns[c]}',
          );
        }
      }
    });

    test('keeps softmax sums of labeler rows within the lint tolerance', () {
      final bytes = encodeBinary(_labelerRows());
      for (var r = 0; r < _labelerRows().length; r++) {
        final decoded = _decodeRow(bytes, r);
        final sum = decoded.sublist(17, 24).fold<double>(0, (a, b) => a + b);
        expect((sum - 1.0).abs(), lessThanOrEqualTo(1e-3));
      }
    });

    test('empty input encodes to a header with zero rows', () {
      final bytes = encodeBinary(const []);
      expect(bytes.length, 16);
      expect(String.fromCharCodes(bytes.sublist(0, 4)), 'ANDS');
      final header = ByteData.sublistView(bytes, 0, 16);
      expect(header.getUint32(4, Endian.little), 1);
      expect(header.getUint64(8, Endian.little), 0);
    });
  });
}
