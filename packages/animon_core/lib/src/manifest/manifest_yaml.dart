// SPDX-License-Identifier: Apache-2.0

import 'manifest.dart';

/// Serializes a [Manifest] back to YAML (see `Manifest.toYaml`).
///
/// The output re-parses to an equal [Manifest] via `parseManifestYaml`, but
/// comments and the original key order of free-form blocks (`simulation.decay`)
/// are not preserved — only structure and values are.
String manifestToYaml(Manifest manifest) {
  final lines = <String>[];
  _emitKey(lines, 'schema_version', manifest.schemaVersion, 0);
  if (manifest.manifestId != null) {
    _emitKey(lines, 'manifest_id', manifest.manifestId, 0);
  }
  if (manifest.description != null) {
    _emitKey(lines, 'description', manifest.description, 0);
  }

  _emitHeader(lines, 'genome', 0);
  _emitKey(lines, 'fixed_at_birth', manifest.genome.fixedAtBirth, 1);
  _emitList(
      lines,
      'genes',
      [
        for (final gene in manifest.genome.genes)
          <String, Object?>{
            'name': gene.name,
            'index': gene.index,
            'range': [gene.rangeMin, gene.rangeMax],
          },
      ],
      1);

  _emitHeader(lines, 'inputs', 0);
  _emitList(
      lines,
      '',
      [
        for (final input in manifest.inputs)
          <String, Object?>{
            'name': input.name,
            'group': input.group.name,
            'index': input.index,
            'type': input.type.name,
            'range': [input.rangeMin, input.rangeMax],
            if (input.derivedFrom != null) 'derived_from': input.derivedFrom,
            if (input.rawUnit != null) 'raw_unit': input.rawUnit,
            'normalization': <String, Object?>{
              'kind': input.normalization.name,
              if (input.params.isNotEmpty) 'params': input.params,
            },
          },
      ],
      1);

  _emitHeader(lines, 'outputs', 0);
  _emitList(
      lines,
      '',
      [
        for (final output in manifest.outputs)
          <String, Object?>{
            'name': output.name,
            'index': output.index,
            'head': output.head.name,
            if (output.rangeMin != null && output.rangeMax != null)
              'range': [output.rangeMin, output.rangeMax],
          },
      ],
      1);

  final simulation = manifest.simulation;
  _emitHeader(lines, 'simulation', 0);
  _emitKey(lines, 'timestep_seconds', simulation.timestepSeconds, 1);
  _emitKey(lines, 'lifespan_days', simulation.lifespanDays, 1);
  _emitHeader(lines, 'decay', 1);
  _emitMap(lines, simulation.decay.raw, 2);

  final evolution = simulation.evolution;
  _emitHeader(lines, 'evolution', 1);
  _emitList(
      lines,
      'stages',
      [
        for (final stage in evolution.stages)
          <String, Object?>{
            'name': stage.name,
            'age_fraction': [stage.ageFractionMin, stage.ageFractionMax],
          },
      ],
      2);
  _emitHeader(lines, 'archetypes', 2);
  for (final entry in evolution.archetypes.entries) {
    _emitHeader(lines, entry.key, 3);
    _emitHeader(lines, 'traits', 4);
    _emitMap(lines, entry.value.traits, 5);
  }

  final catchup = simulation.offlineCatchup;
  _emitHeader(lines, 'offline_catchup', 1);
  _emitKey(lines, 'enabled', catchup.enabled, 2);
  _emitKey(lines, 'source', catchup.source, 2);
  _emitKey(lines, 'max_steps_per_boot', catchup.maxStepsPerBoot, 2);

  final model = manifest.model;
  _emitHeader(lines, 'model', 0);
  _emitKey(lines, 'architecture', model.architecture, 1);
  _emitKey(lines, 'input_size', model.inputSize, 1);
  _emitKey(lines, 'hidden_layers', model.hiddenLayers, 1);
  _emitList(
      lines,
      'heads',
      [
        for (final head in model.heads)
          <String, Object?>{
            'type': head.type.name,
            'size': head.size,
            'output_indices': head.outputIndices,
          },
      ],
      1);
  _emitHeader(lines, 'quantization', 1);
  _emitKey(lines, 'format', model.quantization.format, 2);
  _emitKey(lines, 'target_runtime', model.quantization.targetRuntime, 2);

  final dataset = manifest.dataset;
  _emitHeader(lines, 'dataset', 0);
  _emitKey(lines, 'format', dataset.format, 1);
  _emitKey(lines, 'columns_order', dataset.columnsOrder, 1);
  _emitKey(lines, 'min_samples', dataset.minSamples, 1);
  _emitKey(lines, 'train_val_split', dataset.trainValSplit, 1);

  return '${lines.join('\n')}\n';
}

void _emitKey(List<String> lines, String key, Object? value, int indent) {
  final pad = '  ' * indent;
  if (value is Map<String, Object?>) {
    lines.add('$pad$key:');
    _emitMap(lines, value, indent + 1);
    return;
  }
  if (value is List && !value.any((e) => e is Map)) {
    lines.add('$pad$key: ${_scalarText(value)}');
    return;
  }
  if (value is List) {
    lines.add('$pad$key:');
    _emitListItems(lines, value, indent + 1);
    return;
  }
  lines.add('$pad$key: ${_scalarText(value)}');
}

void _emitHeader(List<String> lines, String key, int indent) {
  lines.add('${'  ' * indent}$key:');
}

void _emitMap(List<String> lines, Map<String, Object?> map, int indent) {
  for (final entry in map.entries) {
    _emitKey(lines, entry.key, entry.value, indent);
  }
}

void _emitList(
    List<String> lines, String key, List<Object?> items, int indent) {
  if (key.isEmpty) {
    _emitListItems(lines, items, indent);
    return;
  }
  _emitHeader(lines, key, indent);
  _emitListItems(lines, items, indent + 1);
}

void _emitListItems(List<String> lines, List<Object?> items, int indent) {
  final pad = '  ' * indent;
  for (final item in items) {
    if (item is Map<String, Object?>) {
      final body = <String>[];
      _emitMap(body, item, 0);
      // Splice the first map line onto the dash: "- key: value".
      lines.add('$pad- ${body.first.trimLeft()}');
      lines.addAll(body.skip(1).map((l) => '$pad  $l'));
    } else {
      lines.add('$pad- ${_scalarText(item)}');
    }
  }
}

String _scalarText(Object? value) {
  if (value is String) return "'${value.replaceAll("'", "''")}'";
  if (value is num || value is bool) return '$value';
  if (value == null) return 'null';
  if (value is List) {
    return '[${value.map(_scalarText).join(', ')}]';
  }
  throw ArgumentError.value(value, 'value', 'unsupported YAML scalar type');
}
