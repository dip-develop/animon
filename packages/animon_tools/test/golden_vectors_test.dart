// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:animon_core/animon_core.dart';
import 'package:animon_tools/animon_tools.dart';
import 'package:test/test.dart';

void main() {
  final manifestPath =
      File('../../examples/manifests/basic.yaml').absolute.path;
  late Manifest manifest;
  late Simulator simulator;

  setUpAll(() {
    manifest = parseManifestYaml(File(manifestPath).readAsStringSync());
    simulator = Simulator(manifest);
  });

  List<GoldenStep> rollout(int seed, int steps) {
    final rng = Rng(seed);
    final initial = roundGoldenState(goldenInitialState(rng, manifest));
    return goldenRollout(
      simulator: simulator,
      initial: initial,
      steps: steps,
      timestepSeconds: manifest.simulation.timestepSeconds.toDouble(),
      rng: rng,
    );
  }

  test('golden round-trip: rendered vectors replay identically', () {
    final rng = Rng(7);
    final initial = roundGoldenState(goldenInitialState(rng, manifest));
    final steps = rollout(7, 30);
    final yaml = renderGoldenYaml(
      manifestPath: manifestPath,
      seed: 7,
      timestepSeconds: manifest.simulation.timestepSeconds,
      initial: initial,
      steps: steps,
    );

    final parsed = parseGoldenYaml(yaml);
    expect(parsed.seed, 7);
    expect(parsed.initial, initial);

    // Replay from the parsed (file) initial state with a fresh RNG.
    final checkRng = Rng(parsed.seed);
    goldenInitialState(checkRng, manifest); // consume the write-mode prefix
    final replayed = goldenRollout(
      simulator: simulator,
      initial: parsed.initial,
      steps: parsed.steps.length,
      timestepSeconds: parsed.timestepSeconds,
      rng: checkRng,
    );
    expect(
        checkGoldenSteps(produced: replayed, recorded: parsed.steps), isEmpty);
  });

  test('golden round-trip: mutating one value fails the check', () {
    final rng = Rng(7);
    final initial = roundGoldenState(goldenInitialState(rng, manifest));
    final steps = rollout(7, 30);
    var yaml = renderGoldenYaml(
      manifestPath: manifestPath,
      seed: 7,
      timestepSeconds: manifest.simulation.timestepSeconds,
      initial: initial,
      steps: steps,
    );

    // Corrupt the first recorded input value (x0 is genome[0]).
    final corrupted = yaml.replaceFirstMapped(
      RegExp(r'(    inputs: \[)([\d.]+)'),
      (m) => '${m.group(1)}0.999999',
    );
    expect(corrupted, isNot(yaml));

    final parsed = parseGoldenYaml(corrupted);
    final checkRng = Rng(parsed.seed);
    goldenInitialState(checkRng, manifest);
    final replayed = goldenRollout(
      simulator: simulator,
      initial: parsed.initial,
      steps: parsed.steps.length,
      timestepSeconds: parsed.timestepSeconds,
      rng: checkRng,
    );
    final errors = checkGoldenSteps(produced: replayed, recorded: parsed.steps);
    expect(errors, isNotEmpty);
    expect(errors.first, contains('step 1'));
    expect(errors.first, contains('input[0]'));
  });

  test('committed example vectors replay identically', () {
    // The `manifest:` field in the vectors files is repo-root relative.
    var root = Directory.current;
    while (!Directory('${root.path}/examples').existsSync()) {
      root = root.parent;
    }
    for (final name in ['seed_0001.yaml', 'seed_0002.yaml']) {
      final file = File('${root.path}/examples/test_vectors/$name');
      final text = file.readAsStringSync();
      final parsed = parseGoldenYaml(text);
      final manifestLine =
          RegExp(r'^manifest:\s*(.+)$', multiLine: true).firstMatch(text)!;
      final docManifest = parseManifestYaml(
          File('${root.path}/${manifestLine.group(1)}').readAsStringSync());
      final sim = Simulator(docManifest);

      final rng = Rng(parsed.seed);
      goldenInitialState(rng, docManifest); // write-mode prefix
      final replayed = goldenRollout(
        simulator: sim,
        initial: parsed.initial,
        steps: parsed.steps.length,
        timestepSeconds: parsed.timestepSeconds,
        rng: rng,
      );
      expect(
          checkGoldenSteps(produced: replayed, recorded: parsed.steps), isEmpty,
          reason: name);
    }
  });

  test('roundGoldenState is idempotent at golden precision', () {
    final state = goldenInitialState(Rng(3), manifest);
    final once = roundGoldenState(state);
    expect(roundGoldenState(once), once);
  });

  test('renderGoldenText export carries the same data as the YAML render', () {
    const seed = 7;
    final steps = rollout(seed, 30);
    final rng = Rng(seed);
    final initial = roundGoldenState(goldenInitialState(rng, manifest));
    final text = renderGoldenText(
      manifestPath: manifestPath,
      seed: seed,
      timestepSeconds: manifest.simulation.timestepSeconds,
      initial: initial,
      steps: steps,
    );

    // Minimal parser mirroring the firmware host-test format.
    final lines = text
        .split('\n')
        .where((l) => l.isNotEmpty && !l.startsWith('#'))
        .toList();
    String valueOf(String key) => lines
        .firstWhere((l) => l.startsWith('$key='))
        .substring(key.length + 1);
    List<double> listOf(String line, String key) {
      final token = line.split(' ').firstWhere((t) => t.startsWith('$key='));
      return token
          .substring(key.length + 1)
          .split(',')
          .map(double.parse)
          .toList();
    }

    expect(valueOf('manifest'), manifestPath);
    expect(int.parse(valueOf('seed')), seed);
    expect(int.parse(valueOf('timestep_seconds')),
        manifest.simulation.timestepSeconds);
    expect(int.parse(valueOf('steps')), steps.length);

    final initialLine = lines.firstWhere((l) => l.startsWith('initial_state'));
    expect(listOf(initialLine, 'genome'), initial.genome);
    expect(double.parse(_kv(initialLine, 'age_days')), initial.ageDays);
    expect(double.parse(_kv(initialLine, 'hunger')), initial.hunger);
    expect(double.parse(_kv(initialLine, 'circadian_offset')),
        initial.circadianOffset);

    final stepLines = lines.where((l) => l.startsWith('step ')).toList();
    expect(stepLines.length, steps.length);
    for (var i = 0; i < steps.length; i++) {
      final line = stepLines[i];
      expect(int.parse(_kv(line, 'index')), steps[i].index);
      expect(double.parse(_kv(line, 'delta_seconds')), steps[i].deltaSeconds);
      expect(int.parse(_kv(line, 'event')), goldenEventId(steps[i].event));
      expect(listOf(line, 'inputs'), steps[i].inputs);
    }
  });
}

String _kv(String line, String key) => line
    .split(' ')
    .firstWhere((t) => t.startsWith('$key='))
    .substring(key.length + 1);
