// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:animon_tools/animon_tools.dart';
import 'package:args/args.dart';
import 'package:path/path.dart' as p;

/// Lints dataset JSONL/CSV files against schemas/dataset.schema.json
/// semantics (column presence, numeric types, ranges, softmax-head sum).
/// Exits 0 when clean, 1 on any violation, 2 on usage/IO errors.
Future<void> main(List<String> args) async {
  final parser = ArgParser()..addFlag('help', abbr: 'h', negatable: false);
  final results = parser.parse(args);

  if (results['help'] as bool || results.rest.isEmpty) {
    stdout.writeln('Usage: dataset_lint <file.jsonl|file.csv>');
    exit(results.rest.isEmpty && !(results['help'] as bool) ? 64 : 0);
  }

  final path = results.rest.first;
  final file = File(path);
  if (!file.existsSync()) {
    stderr.writeln('error: file not found: $path');
    exit(2);
  }

  final extension = p.extension(path).toLowerCase();
  final content = file.readAsStringSync();
  final errors = switch (extension) {
    '.jsonl' || '.ndjson' => lintDatasetJsonLines(content),
    '.csv' => lintDatasetCsv(content),
    _ => <String>[
        'error: unsupported extension "$extension" '
            '(expected .jsonl, .ndjson or .csv)'
      ],
  };

  if (errors.isEmpty) {
    stdout.writeln('OK: $path is a valid Animon dataset.');
    exit(0);
  }
  stderr.writeln('INVALID: $path (${errors.length} error'
      '${errors.length == 1 ? '' : 's'})');
  for (final error in errors) {
    stderr.writeln('  - $error');
  }
  exit(1);
}
