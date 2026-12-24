// SPDX-License-Identifier: Apache-2.0

import 'manifest.dart';

/// A single semantic problem found in a parsed [Manifest].
class ValidationIssue {
  const ValidationIssue(this.path, this.message);

  /// Dotted path of the offending node (e.g. `inputs[1].index`, `model.heads`).
  final String path;
  final String message;

  @override
  String toString() => '$path: $message';
}

/// Result of [validateManifest]. The validator never throws on semantic
/// problems — it collects every issue so callers (CLI, Studio) can report
/// them all at once. An empty [issues] list means the manifest is valid.
class ValidationReport {
  const ValidationReport(this.issues);

  final List<ValidationIssue> issues;

  bool get isValid => issues.isEmpty;
}

/// Semantically validates a parsed [Manifest]: index layout, head coverage,
/// value ranges and cross-section consistency. Structural problems (missing
/// keys, wrong types) are the loader's job — they throw
/// [ParseManifestException] before this runs.
ValidationReport validateManifest(Manifest manifest) {
  final issues = <ValidationIssue>[];

  _checkSemver(manifest.schemaVersion, issues);
  _checkInputs(manifest, issues);
  _checkOutputs(manifest, issues);
  _checkGenomeMatchesInputs(manifest, issues);
  _checkModel(manifest, issues);

  return ValidationReport(issues);
}

final _semverPattern = RegExp(r'^\d+\.\d+\.\d+$');

void _checkSemver(String version, List<ValidationIssue> issues) {
  if (!_semverPattern.hasMatch(version)) {
    issues.add(ValidationIssue(
        'schema_version', 'must be semver-shaped (X.Y.Z), got "$version"'));
  }
}

void _checkInputs(Manifest manifest, List<ValidationIssue> issues) {
  final seen = <int>{};
  for (var i = 0; i < manifest.inputs.length; i++) {
    final input = manifest.inputs[i];
    final path = 'inputs[$i]';
    if (!seen.add(input.index)) {
      issues.add(ValidationIssue(
          '$path.index', 'duplicate input index ${input.index}'));
    }
    if (input.index < 0 || input.index > 16) {
      issues.add(ValidationIssue('$path.index', 'must be in [0, 16]'));
    }
    _checkRange(input.name, input.rangeMin, input.rangeMax, path, issues);
  }
  for (var expected = 0; expected <= 16; expected++) {
    if (!seen.contains(expected)) {
      issues.add(ValidationIssue('inputs', 'missing input index $expected'));
    }
  }
}

void _checkRange(String name, double min, double max, String path,
    List<ValidationIssue> issues) {
  // circadian_offset is the one input pinned to [-1, 1]; everything else
  // must stay within [0, 1].
  if (name == 'circadian_offset') {
    if (min != -1.0 || max != 1.0) {
      issues.add(ValidationIssue('$path.range',
          'circadian_offset range must be [-1, 1], got [$min, $max]'));
    }
    return;
  }
  if (min < 0.0 || max > 1.0 || min > max) {
    issues.add(ValidationIssue(
        '$path.range', 'range must be within [0, 1], got [$min, $max]'));
  }
}

void _checkOutputs(Manifest manifest, List<ValidationIssue> issues) {
  final seen = <int>{};
  final softmax = <int>[];
  final sigmoid = <int>[];
  for (var i = 0; i < manifest.outputs.length; i++) {
    final output = manifest.outputs[i];
    final path = 'outputs[$i]';
    if (!seen.add(output.index)) {
      issues.add(ValidationIssue(
          '$path.index', 'duplicate output index ${output.index}'));
    }
    if (output.index < 0 || output.index > 8) {
      issues.add(ValidationIssue('$path.index', 'must be in [0, 8]'));
    }
    (output.head == HeadType.softmax ? softmax : sigmoid).add(output.index);
    if (output.rangeMin != null && output.rangeMax != null) {
      _checkRange(
          output.name, output.rangeMin!, output.rangeMax!, path, issues);
    }
  }
  for (var expected = 0; expected <= 8; expected++) {
    if (!seen.contains(expected)) {
      issues.add(ValidationIssue('outputs', 'missing output index $expected'));
    }
  }
  _checkHeadCoverage('softmax', softmax, 7, 0, issues);
  _checkHeadCoverage('sigmoid', sigmoid, 2, 7, issues);
}

void _checkHeadCoverage(String head, List<int> indices, int expectedSize,
    int firstIndex, List<ValidationIssue> issues) {
  if (indices.length != expectedSize) {
    issues.add(ValidationIssue('outputs',
        '$head head must have exactly $expectedSize outputs, got ${indices.length}'));
    return;
  }
  final sorted = indices.toList()..sort();
  for (var i = 0; i < expectedSize; i++) {
    if (sorted[i] != firstIndex + i) {
      issues.add(ValidationIssue('outputs',
          '$head head must cover indices $firstIndex–${firstIndex + expectedSize - 1}, got $sorted'));
      return;
    }
  }
}

void _checkGenomeMatchesInputs(
    Manifest manifest, List<ValidationIssue> issues) {
  final genes = manifest.genome.genes;
  if (genes.length != 6) {
    issues.add(ValidationIssue(
        'genome.genes', 'must have exactly 6 genes, got ${genes.length}'));
    return;
  }
  for (var i = 0; i < genes.length; i++) {
    final gene = genes[i];
    if (gene.index != i) {
      issues.add(ValidationIssue('genome.genes[$i].index', 'must be $i'));
    }
    final input = manifest.inputs.length > i ? manifest.inputs[i] : null;
    if (input == null || input.name != gene.name) {
      issues.add(ValidationIssue('genome.genes[$i].name',
          'must match first six inputs by name (expected "${gene.name}", got "${input?.name}")'));
    }
  }
}

void _checkModel(Manifest manifest, List<ValidationIssue> issues) {
  if (manifest.model.hiddenLayers.isEmpty) {
    issues.add(ValidationIssue('model.hidden_layers', 'must not be empty'));
  }
  if (manifest.model.inputSize != manifest.inputs.length) {
    issues.add(ValidationIssue('model.input_size',
        'must equal the number of inputs (${manifest.inputs.length}), got ${manifest.model.inputSize}'));
  }
  final headSizes =
      manifest.model.heads.fold<int>(0, (sum, head) => sum + head.size);
  if (headSizes != manifest.outputs.length) {
    issues.add(ValidationIssue('model.heads',
        'head sizes must sum to ${manifest.outputs.length} (got $headSizes)'));
  }
}
