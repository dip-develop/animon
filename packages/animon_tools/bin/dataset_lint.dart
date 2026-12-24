// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

/// Lints dataset JSONL files against schemas/dataset.schema.json.
///
/// TODO: implement row-level validation (column order, ranges, softmax head
/// consistency) using animon_core's DatasetRow model.
Future<void> main(List<String> args) async {
  stdout.writeln('dataset_lint: not implemented');
  exit(0);
}
