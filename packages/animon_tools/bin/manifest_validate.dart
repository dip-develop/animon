// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:args/args.dart';
import 'package:animon_tools/animon_tools.dart';

/// Validates an Animon manifest YAML against the structural rules of
/// schemas/manifest.schema.json. Exits 0 when valid, 1 otherwise.
Future<void> main(List<String> args) async {
  final parser = ArgParser()..addFlag('help', abbr: 'h', negatable: false);
  final results = parser.parse(args);

  if (results['help'] as bool || results.rest.isEmpty) {
    stdout.writeln('Usage: manifest_validate <manifest.yaml>');
    exit(results.rest.isEmpty && !(results['help'] as bool) ? 64 : 0);
  }

  final file = File(results.rest.first);
  if (!file.existsSync()) {
    stderr.writeln('error: file not found: ${file.path}');
    exit(2);
  }

  final errors = validateManifestYaml(file.readAsStringSync());
  if (errors.isEmpty) {
    stdout.writeln('OK: ${file.path} is a valid Animon manifest.');
    exit(0);
  }
  stderr.writeln('INVALID: ${file.path}');
  for (final error in errors) {
    stderr.writeln('  - $error');
  }
  exit(1);
}
