// SPDX-License-Identifier: Apache-2.0

import 'dart:typed_data';

import 'dataset.dart';

/// Encodes [rows] as newline-delimited JSON (issue #13): one compact object per
/// line, every line terminated by `\n`. The row shape is the one described by
/// schemas/dataset.schema.json and re-checked by the dataset linter. An empty
/// [rows] encodes to the empty string, since a JSONL file has no header.
String encodeJsonl(List<DatasetRow> rows) {
  final buffer = StringBuffer();
  for (final row in rows) {
    buffer
      ..write(row.toJsonLine())
      ..write('\n');
  }
  return buffer.toString();
}

/// Encodes [rows] as CSV (issue #13): a header line with the 26 schema column
/// names, then one comma-separated line per row, every line terminated by
/// `\n`. Values are rendered with Dart's shortest round-trip double form
/// (`double.toString()`), so re-parsing a cell yields the bit-identical double;
/// no quoting is needed because that rendering never contains a comma. An empty
/// [rows] encodes to the header line only, keeping the file schema-valid for
/// consumers that require a header.
String encodeCsv(List<DatasetRow> rows) {
  final buffer = StringBuffer('${datasetRowColumns.join(',')}\n');
  for (final row in rows) {
    buffer
      ..writeAll(row.values, ',')
      ..write('\n');
  }
  return buffer.toString();
}

/// Encodes [rows] into the compact ANDS binary format (issue #13), which
/// schemas/dataset.schema.json does not cover — this docstring is its spec.
///
/// Byte layout, little-endian throughout:
///
/// | offset | size            | field                                     |
/// |--------|-----------------|-------------------------------------------|
/// | 0      | 4               | ASCII magic `ANDS` (`41 4E 44 53`)        |
/// | 4      | 4 (uint32)      | format version, currently 1               |
/// | 8      | 8 (uint64)      | row count                                 |
/// | 16     | 104 * rowCount  | rows: 26 IEEE-754 float32 each            |
///
/// Values inside a row follow [datasetRowColumns] order: x0..x16 then y0..y8,
/// 4 bytes per value, so the whole buffer is `16 + 104 * rowCount` bytes. An
/// empty [rows] encodes to the 16-byte header with a row count of 0.
///
/// float32 carries ~7 decimal digits, so each value gains at most a relative
/// error of 2^-24; summing the seven softmax outputs y0..y6 therefore drifts by
/// well under 1e-6, inside the 1e-3 tolerance the dataset schema enforces.
Uint8List encodeBinary(List<DatasetRow> rows) {
  const headerBytes = 16;
  const rowBytes = 26 * 4; // datasetRowColumns.length, fixed by the schema.
  const version = 1;
  const magic = [0x41, 0x4E, 0x44, 0x53]; // "ANDS"

  final data = ByteData(headerBytes + rows.length * rowBytes);
  for (var i = 0; i < magic.length; i++) {
    data.setUint8(i, magic[i]);
  }
  data
    ..setUint32(4, version, Endian.little)
    ..setUint64(8, rows.length, Endian.little);

  for (var r = 0; r < rows.length; r++) {
    final offset = headerBytes + r * rowBytes;
    final values = rows[r].values;
    for (var i = 0; i < values.length; i++) {
      data.setFloat32(offset + i * 4, values[i], Endian.little);
    }
  }
  return data.buffer.asUint8List();
}
