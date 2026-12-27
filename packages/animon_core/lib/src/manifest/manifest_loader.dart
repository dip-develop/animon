// SPDX-License-Identifier: Apache-2.0

import 'dart:convert';

import 'package:yaml/yaml.dart';

import 'manifest.dart';

/// Thrown when a manifest document is structurally malformed: missing
/// required keys, wrong types or unknown enum values. [message] carries the
/// YAML/JSON path of the offending node (e.g. `inputs[3].group`).
class ParseManifestException implements Exception {
  const ParseManifestException(this.message);

  final String message;

  @override
  String toString() => 'ParseManifestException: $message';
}

/// Parses a manifest YAML document into typed models.
///
/// Throws [ParseManifestException] on malformed input; semantic problems
/// (index layout, head coverage, ranges) are reported by `validateManifest`.
Manifest parseManifestYaml(String source) {
  final dynamic doc;
  try {
    doc = loadYaml(source);
  } on YamlException catch (e) {
    throw ParseManifestException('YAML parse error: ${e.message}');
  }
  return manifestFromMap(doc);
}

/// Parses a manifest JSON document into typed models.
Manifest parseManifestJson(String source) {
  final dynamic doc;
  try {
    doc = jsonDecode(source);
  } on FormatException catch (e) {
    throw ParseManifestException('JSON parse error: ${e.message}');
  }
  return manifestFromMap(doc);
}

/// Builds a [Manifest] from an already-parsed map. Accepts both plain Dart
/// maps (JSON, `jsonDecode`) and `YamlMap` nodes (`loadYaml`).
Manifest manifestFromMap(dynamic doc) {
  final root = _map(doc, '');
  for (final key in [
    'schema_version',
    'genome',
    'inputs',
    'outputs',
    'simulation',
    'model',
    'dataset',
  ]) {
    if (!root.containsKey(key)) {
      throw ParseManifestException('Missing top-level key: $key');
    }
  }
  return Manifest(
    schemaVersion: _string(root, 'schema_version'),
    manifestId: _optString(root, 'manifest_id'),
    description: _optString(root, 'description'),
    genome: _genome(_map(_required(root, 'genome'), 'genome')),
    inputs: [
      for (var i = 0;
          i < _list(_required(root, 'inputs'), 'inputs').length;
          i++)
        _input(
            _map(_list(_required(root, 'inputs'), 'inputs')[i], 'inputs[$i]'),
            i),
    ],
    outputs: [
      for (var i = 0;
          i < _list(_required(root, 'outputs'), 'outputs').length;
          i++)
        _output(
            _map(
                _list(_required(root, 'outputs'), 'outputs')[i], 'outputs[$i]'),
            i),
    ],
    simulation: _simulation(_map(_required(root, 'simulation'), 'simulation')),
    model: _model(_map(_required(root, 'model'), 'model')),
    dataset: _dataset(_map(_required(root, 'dataset'), 'dataset')),
  );
}

GenomeSpec _genome(Map<dynamic, dynamic> node) {
  final fixedAtBirth = _bool(node, 'fixed_at_birth', 'genome');
  final genes = <GeneSpec>[];
  final list = _list(_required(node, 'genes'), 'genome.genes');
  for (var i = 0; i < list.length; i++) {
    final g = _map(list[i], 'genome.genes[$i]');
    final range = _range(g, 'genome.genes[$i]');
    genes.add(GeneSpec(
      name: _string(g, 'name'),
      index: _int(g, 'index', 'genome.genes[$i]'),
      rangeMin: range.$1,
      rangeMax: range.$2,
    ));
  }
  return GenomeSpec(fixedAtBirth: fixedAtBirth, genes: genes);
}

InputSpec _input(Map<dynamic, dynamic> node, int position) {
  final path = 'inputs[$position]';
  final norm = _map(_required(node, 'normalization'), '$path.normalization');
  final range = _range(node, path);
  return InputSpec(
    name: _string(node, 'name'),
    group: _enum<InputGroup>(node, 'group', InputGroup.values, path),
    index: _int(node, 'index', path),
    type: _enum<InputValueType>(node, 'type', InputValueType.values, path),
    rangeMin: range.$1,
    rangeMax: range.$2,
    normalization: _enum<NormalizationKind>(
        norm, 'kind', NormalizationKind.values, '$path.normalization'),
    params: _optParams(norm, '$path.normalization'),
    derivedFrom: _optString(node, 'derived_from'),
    rawUnit: _optString(node, 'raw_unit'),
  );
}

OutputSpec _output(Map<dynamic, dynamic> node, int position) {
  final path = 'outputs[$position]';
  return OutputSpec(
    name: _string(node, 'name'),
    index: _int(node, 'index', path),
    head: _enum<HeadType>(node, 'head', HeadType.values, path),
    rangeMin: node.containsKey('range') ? _range(node, path).$1 : null,
    rangeMax: node.containsKey('range') ? _range(node, path).$2 : null,
  );
}

SimulationSpec _simulation(Map<dynamic, dynamic> node) {
  final decayNode = _map(_required(node, 'decay'), 'simulation.decay');
  final evoNode = _map(_required(node, 'evolution'), 'simulation.evolution');
  final catchupNode =
      _map(_required(node, 'offline_catchup'), 'simulation.offline_catchup');

  final stages = <StageSpec>[];
  final stageList =
      _list(_required(evoNode, 'stages'), 'simulation.evolution.stages');
  for (var i = 0; i < stageList.length; i++) {
    final s = _map(stageList[i], 'simulation.evolution.stages[$i]');
    final fraction =
        _pairList(s, 'age_fraction', 'simulation.evolution.stages[$i]');
    stages.add(StageSpec(
      name: _string(s, 'name'),
      ageFractionMin: fraction.$1,
      ageFractionMax: fraction.$2,
    ));
  }

  final archetypesNode =
      _map(_required(evoNode, 'archetypes'), 'simulation.evolution.archetypes');
  final archetypes = <String, ArchetypeSpec>{};
  for (final entry in archetypesNode.entries) {
    final path = 'simulation.evolution.archetypes.${entry.key}';
    final traits =
        _map(_required(_map(entry.value, path), 'traits'), '$path.traits');
    archetypes['${entry.key}'] = ArchetypeSpec(
        name: '${entry.key}', traits: _scalarMap(traits, '$path.traits'));
  }

  return SimulationSpec(
    timestepSeconds: _int(node, 'timestep_seconds', 'simulation'),
    lifespanDays: _int(node, 'lifespan_days', 'simulation'),
    decay: DecaySpec(raw: _scalarMap(decayNode, 'simulation.decay')),
    evolution: EvolutionSpec(stages: stages, archetypes: archetypes),
    offlineCatchup: OfflineCatchupSpec(
      enabled: _bool(catchupNode, 'enabled', 'simulation.offline_catchup'),
      source: _string(catchupNode, 'source'),
      maxStepsPerBoot:
          _int(catchupNode, 'max_steps_per_boot', 'simulation.offline_catchup'),
    ),
  );
}

const _targetRuntimes = ['tflm', 'espdl'];

ModelSpec _model(Map<dynamic, dynamic> node) {
  final quantNode = _map(_required(node, 'quantization'), 'model.quantization');
  final heads = <HeadSpec>[];
  final headList = _list(_required(node, 'heads'), 'model.heads');
  for (var i = 0; i < headList.length; i++) {
    final h = _map(headList[i], 'model.heads[$i]');
    heads.add(HeadSpec(
      type: _enum<HeadType>(h, 'type', HeadType.values, 'model.heads[$i]'),
      size: _int(h, 'size', 'model.heads[$i]'),
      outputIndices: [
        for (final v in _list(
            _required(h, 'output_indices'), 'model.heads[$i].output_indices'))
          _num(v, 'model.heads[$i].output_indices').toInt(),
      ],
    ));
  }
  return ModelSpec(
    architecture: _string(node, 'architecture'),
    inputSize: _int(node, 'input_size', 'model'),
    hiddenLayers: [
      for (final v
          in _list(_required(node, 'hidden_layers'), 'model.hidden_layers'))
        _num(v, 'model.hidden_layers').toInt(),
    ],
    heads: heads,
    quantization: QuantizationSpec(
      format: _string(quantNode, 'format'),
      targetRuntime: _targetRuntime(quantNode),
    ),
  );
}

String _targetRuntime(Map<dynamic, dynamic> node) {
  final value = _string(node, 'target_runtime');
  if (!_targetRuntimes.contains(value)) {
    throw ParseManifestException(
        'model.quantization.target_runtime: must be one of '
        '${_targetRuntimes.join('|')}, got "$value"');
  }
  return value;
}

DatasetSpec _dataset(Map<dynamic, dynamic> node) {
  return DatasetSpec(
    format: _string(node, 'format'),
    columnsOrder: _string(node, 'columns_order'),
    minSamples: _int(node, 'min_samples', 'dataset'),
    trainValSplit: [
      for (final v in _list(
          _required(node, 'train_val_split'), 'dataset.train_val_split'))
        _num(v, 'dataset.train_val_split').toDouble(),
    ],
  );
}

Map<dynamic, dynamic> _map(dynamic node, String path) {
  if (node is! Map) {
    throw ParseManifestException(
        path.isEmpty ? 'manifest' : '$path: must be a mapping');
  }
  return node;
}

dynamic _required(Map<dynamic, dynamic> node, String key) {
  if (!node.containsKey(key)) {
    throw ParseManifestException('Missing required key: $key');
  }
  return node[key];
}

List<dynamic> _list(dynamic node, String path) {
  if (node is! List) throw ParseManifestException('$path: must be a list');
  return node;
}

String _string(Map<dynamic, dynamic> node, String key) {
  final value = _required(node, key);
  if (value is! String) throw ParseManifestException('$key: must be a string');
  return value;
}

String? _optString(Map<dynamic, dynamic> node, String key) {
  final value = node[key];
  if (value == null) return null;
  if (value is! String) throw ParseManifestException('$key: must be a string');
  return value;
}

bool _bool(Map<dynamic, dynamic> node, String key, String path) {
  final value = _required(node, key);
  if (value is! bool) {
    throw ParseManifestException('$path.$key: must be a boolean');
  }
  return value;
}

num _num(dynamic value, String path) {
  if (value is! num) throw ParseManifestException('$path: must be a number');
  return value;
}

int _int(Map<dynamic, dynamic> node, String key, String path) {
  final value = _required(node, key);
  if (value is! int) {
    throw ParseManifestException('$path.$key: must be an integer');
  }
  return value;
}

(double, double) _range(Map<dynamic, dynamic> node, String path) {
  return _pairList(node, 'range', path);
}

(double, double) _pairList(
    Map<dynamic, dynamic> node, String key, String path) {
  final list = _list(_required(node, key), '$path.$key');
  if (list.length != 2) {
    throw ParseManifestException('$path.$key: must be [min, max]');
  }
  return (
    _num(list[0], '$path.$key').toDouble(),
    _num(list[1], '$path.$key').toDouble()
  );
}

T _enum<T extends Enum>(
    Map<dynamic, dynamic> node, String key, List<T> allowed, String path) {
  final value = _required(node, key);
  for (final candidate in allowed) {
    if (value == candidate.name) return candidate;
  }
  throw ParseManifestException(
      '$path.$key: must be one of ${allowed.map((e) => e.name).join('|')}');
}

Map<String, Object?> _optParams(Map<dynamic, dynamic> node, String path) {
  final params = node['params'];
  if (params == null) return const {};
  return _scalarMap(_map(params, '$path.params'), '$path.params');
}

/// Converts a parsed YAML/JSON map into plain Dart types (YamlMap -> Map,
/// YamlList -> List) so that equality and hashing work without yaml imports.
Map<String, Object?> _scalarMap(Map<dynamic, dynamic> node, String path) {
  final result = <String, Object?>{};
  for (final entry in node.entries) {
    result['${entry.key}'] = _plainValue(entry.value, '$path.${entry.key}');
  }
  return result;
}

Object? _plainValue(dynamic value, String path) {
  if (value is Map) {
    final out = <String, Object?>{};
    for (final entry in value.entries) {
      out['${entry.key}'] = _plainValue(entry.value, '$path.${entry.key}');
    }
    return out;
  }
  if (value is List) {
    return [for (final v in value) _plainValue(v, path)];
  }
  if (value == null || value is num || value is bool || value is String) {
    return value;
  }
  throw ParseManifestException('$path: unsupported value type');
}
