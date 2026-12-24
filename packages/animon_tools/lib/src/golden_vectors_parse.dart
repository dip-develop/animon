// SPDX-License-Identifier: Apache-2.0

import 'package:animon_core/animon_core.dart';
import 'package:yaml/yaml.dart';

/// Parsed golden-vectors file (see renderGoldenYaml for the format).
class GoldenVectorsFile {
  const GoldenVectorsFile({
    required this.seed,
    required this.timestepSeconds,
    required this.initial,
    required this.steps,
  });

  final int seed;
  final double timestepSeconds;
  final PetState initial;
  final List<Map<Object?, Object?>> steps;
}

/// Parses a golden-vectors YAML document. Throws [FormatException] on
/// structural problems so the CLI can report them cleanly.
GoldenVectorsFile parseGoldenYaml(String source) {
  final doc = loadYaml(source);
  if (doc is! Map) {
    throw const FormatException('golden vectors: root must be a mapping');
  }

  int intField(String key) {
    final value = doc[key];
    if (value is! int) {
      throw FormatException('golden vectors: $key must be an int');
    }
    return value;
  }

  double numField(String key) {
    final value = doc[key];
    if (value is! num) {
      throw FormatException('golden vectors: $key must be a number');
    }
    return value.toDouble();
  }

  final initialNode = doc['initial_state'];
  if (initialNode is! Map) {
    throw const FormatException(
        'golden vectors: initial_state must be a mapping');
  }
  double initialStateField(String key) {
    final value = initialNode[key];
    if (value is! num) {
      throw FormatException(
          'golden vectors: initial_state.$key must be a number');
    }
    return value.toDouble();
  }

  final genomeNode = initialNode['genome'];
  if (genomeNode is! List) {
    throw const FormatException(
        'golden vectors: initial_state.genome must be a list');
  }

  final stepsNode = doc['states'];
  if (stepsNode is! List) {
    throw const FormatException('golden vectors: states must be a list');
  }

  return GoldenVectorsFile(
    seed: intField('seed'),
    timestepSeconds: numField('timestep_seconds'),
    initial: PetState(
      genome: [for (final g in genomeNode) (g as num).toDouble()],
      ageDays: initialStateField('age_days'),
      hunger: initialStateField('hunger'),
      energy: initialStateField('energy'),
      health: initialStateField('health'),
      hygiene: initialStateField('hygiene'),
      happiness: initialStateField('happiness'),
      stress: initialStateField('stress'),
      discipline: initialStateField('discipline'),
      trust: initialStateField('trust'),
      timeSinceInteraction: initialStateField('time_since_interaction'),
      circadianOffset: initialStateField('circadian_offset'),
    ),
    steps: [
      for (final step in stepsNode)
        if (step is Map) step else const {},
    ],
  );
}
