// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:animon_core/animon_core.dart';
import 'package:animon_tools/animon_tools.dart';
import 'package:args/args.dart';

/// Generates and replays golden test vectors (examples/test_vectors/) so the
/// Dart simulation and the C firmware stay numerically in sync.
///
/// Write mode:  `golden_test --manifest <path> --seed <n> --steps <k> [--out <yaml>] [--export <txt>]`
/// Check mode:  `golden_test --check [--vectors <yaml>]`
///
/// `--export` additionally writes the flat machine-readable companion format
/// consumed by the firmware host tests (see renderGoldenText).
///
/// Exits 0 on success, 1 on a check mismatch, 2 on usage/IO errors.
Future<void> main(List<String> args) async {
  final parser = ArgParser()
    ..addFlag('help', abbr: 'h', negatable: false)
    ..addOption('manifest', help: 'Manifest YAML used for the rollout.')
    ..addOption('seed', help: 'RNG seed for the scripted event schedule.')
    ..addOption('steps', help: 'Number of timesteps to simulate.')
    ..addOption('out', help: 'Write the vectors YAML here (default stdout).')
    ..addOption('export',
        help: 'Also write the flat machine-readable vectors text here '
            '(firmware host-test format)')
    ..addFlag('check',
        negatable: false, help: 'Replay and compare against --vectors.')
    ..addOption('vectors',
        help: 'Vectors file to check in --check mode '
            '(default examples/test_vectors/seed_0001.yaml).');
  final ArgResults results;
  try {
    results = parser.parse(args);
  } on FormatException catch (e) {
    stderr.writeln('error: ${e.message}');
    _usage(parser);
    exit(2);
  }

  if (results['help'] as bool) {
    _usage(parser);
    exit(0);
  }

  try {
    if (results['check'] as bool) {
      exit(await _check(results));
    }
    exit(await _generate(results, parser));
  } on FormatException catch (e) {
    stderr.writeln('error: $e');
    exit(2);
  }
}

void _usage(ArgParser parser) {
  stdout.writeln('Usage: golden_test --manifest <path> --seed <n> '
      '--steps <k> [--out <yaml>] [--export <txt>] '
      '| --check [--vectors <yaml>]');
  stdout.writeln(parser.usage);
}

Future<int> _generate(ArgResults results, ArgParser parser) async {
  final manifestPath = results['manifest'] as String?;
  final seedText = results['seed'] as String?;
  final stepsText = results['steps'] as String?;
  if (manifestPath == null || seedText == null || stepsText == null) {
    stderr.writeln('error: --manifest, --seed and --steps are required');
    _usage(parser);
    return 2;
  }
  final seed = int.tryParse(seedText);
  final steps = int.tryParse(stepsText);
  if (seed == null || steps == null || steps <= 0) {
    stderr.writeln('error: --seed and --steps must be positive integers');
    return 2;
  }

  final manifestFile = File(manifestPath);
  if (!manifestFile.existsSync()) {
    stderr.writeln('error: file not found: $manifestPath');
    return 2;
  }
  final manifest = parseManifestYaml(manifestFile.readAsStringSync());
  final simulator = Simulator(manifest);

  final rng = Rng(seed);
  // Round before rolling out so check mode (which replays from the rounded
  // initial state in the file) reproduces every step bit-for-bit.
  final initial = roundGoldenState(goldenInitialState(rng, manifest));
  final rollout = goldenRollout(
    simulator: simulator,
    initial: initial,
    steps: steps,
    timestepSeconds: simulator.manifest.simulation.timestepSeconds.toDouble(),
    rng: rng,
  );

  final yaml = renderGoldenYaml(
    manifestPath: manifestPath,
    seed: seed,
    timestepSeconds: simulator.manifest.simulation.timestepSeconds,
    initial: initial,
    steps: rollout,
  );

  final out = results['out'] as String?;
  if (out == null) {
    stdout.write(yaml);
  } else {
    File(out)
      ..createSync(recursive: true)
      ..writeAsStringSync(yaml);
    stderr.writeln('wrote $out (${rollout.length} steps)');
  }

  final export = results['export'] as String?;
  if (export != null) {
    final text = renderGoldenText(
      manifestPath: manifestPath,
      seed: seed,
      timestepSeconds: simulator.manifest.simulation.timestepSeconds,
      initial: initial,
      steps: rollout,
    );
    File(export)
      ..createSync(recursive: true)
      ..writeAsStringSync(text);
    stderr.writeln('wrote $export (${rollout.length} steps)');
  }
  return 0;
}

Future<int> _check(ArgResults results) async {
  final vectorsPath =
      results['vectors'] as String? ?? 'examples/test_vectors/seed_0001.yaml';
  final vectorsFile = File(vectorsPath);
  if (!vectorsFile.existsSync()) {
    stderr.writeln('error: file not found: $vectorsPath');
    return 2;
  }

  final parsed = parseGoldenYaml(vectorsFile.readAsStringSync());

  // The manifest recorded in the vectors file drives the replay.
  final docManifestPath = _manifestPathOf(vectorsFile.readAsStringSync());
  if (docManifestPath == null) {
    stderr.writeln('error: $vectorsPath has no `manifest:` field');
    return 2;
  }
  final manifestFile = File(docManifestPath);
  if (!manifestFile.existsSync()) {
    stderr.writeln('error: manifest not found: $docManifestPath');
    return 2;
  }
  final manifest = parseManifestYaml(manifestFile.readAsStringSync());
  final simulator = Simulator(manifest);

  if (parsed.initial.genome.length != manifest.genome.genes.length) {
    stderr.writeln('error: initial_state.genome length '
        '${parsed.initial.genome.length} does not match manifest '
        '(${manifest.genome.genes.length} genes)');
    return 2;
  }

  // Reproduce the exact RNG consumption order of write mode: the initial
  // state draws from the seeded stream first, then the event schedule. The
  // regenerated initial state is discarded (the file's is authoritative) but
  // its stream position must be replayed to align the event draws.
  final rng = Rng(parsed.seed);
  goldenInitialState(rng, manifest);
  final rollout = goldenRollout(
    simulator: simulator,
    initial: parsed.initial,
    steps: parsed.steps.length,
    timestepSeconds: parsed.timestepSeconds,
    rng: rng,
  );

  final errors = checkGoldenSteps(produced: rollout, recorded: parsed.steps);
  if (errors.isEmpty) {
    stdout.writeln('OK: $vectorsPath replays identically '
        '(${rollout.length} steps).');
    return 0;
  }
  stderr.writeln('MISMATCH: $vectorsPath');
  for (final error in errors.take(20)) {
    stderr.writeln('  - $error');
  }
  if (errors.length > 20) {
    stderr.writeln('  ... ${errors.length - 20} more');
  }
  return 1;
}

String? _manifestPathOf(String yamlText) {
  for (final line in yamlText.split('\n')) {
    final match = RegExp(r'^manifest:\s*(.+)$').firstMatch(line);
    if (match != null) return match.group(1)!.trim();
  }
  return null;
}
