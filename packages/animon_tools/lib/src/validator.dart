// SPDX-License-Identifier: Apache-2.0

import 'package:yaml/yaml.dart';

/// Validates a manifest YAML document and returns a list of human-readable
/// errors. An empty list means the manifest is structurally valid.
List<String> validateManifestYaml(String yamlText) {
  final dynamic doc;
  try {
    doc = loadYaml(yamlText);
  } on YamlException catch (e) {
    return ['YAML parse error: ${e.message}'];
  }
  if (doc is! Map) {
    return ['Manifest root must be a mapping'];
  }
  return validateManifest(doc);
}

/// Validates an already-parsed manifest map. Returns human-readable errors;
/// empty list means valid.
List<String> validateManifest(Map<dynamic, dynamic> doc) {
  final errors = <String>[];

  const requiredTop = [
    'schema_version',
    'genome',
    'inputs',
    'outputs',
    'simulation',
    'model',
    'dataset',
  ];
  for (final key in requiredTop) {
    if (!doc.containsKey(key)) errors.add('Missing top-level key: $key');
  }

  final version = doc['schema_version'];
  if (version != null && version is! String) {
    errors.add('schema_version must be a string');
  }

  _validateGenome(doc['genome'], errors);
  final inputCount = _validateInputs(doc['inputs'], errors);
  _validateOutputs(doc['outputs'], errors);
  _validateSimulation(doc['simulation'], errors);
  _validateModel(doc['model'], inputCount, errors);
  _validateDataset(doc['dataset'], errors);

  return errors;
}

void _fail(List<String> errors, String path, String message) {
  errors.add('$path: $message');
}

void _requireMap(dynamic node, String path, List<String> errors) {
  if (node != null && node is! Map) {
    _fail(errors, path, 'must be a mapping');
  }
}

void _validateGenome(dynamic node, List<String> errors) {
  const path = 'genome';
  _requireMap(node, path, errors);
  if (node is! Map) return;
  if (node['fixed_at_birth'] is! bool) {
    _fail(errors, '$path.fixed_at_birth', 'must be a boolean');
  }
  final genes = node['genes'];
  if (genes is! List || genes.length != 6) {
    _fail(errors, '$path.genes', 'must be a list of exactly 6 genes');
    return;
  }
  final indices = <int>{};
  for (var i = 0; i < genes.length; i++) {
    final gene = genes[i];
    final gPath = '$path.genes[$i]';
    _requireMap(gene, gPath, errors);
    if (gene is! Map) continue;
    if (gene['name'] is! String) {
      _fail(errors, '$gPath.name', 'must be a string');
    }
    final index = gene['index'];
    if (index is! int || index < 0 || index > 5) {
      _fail(errors, '$gPath.index', 'must be an integer in [0, 5]');
    } else if (!indices.add(index)) {
      _fail(errors, '$gPath.index', 'duplicate gene index $index');
    }
    final range = gene['range'];
    if (range is! List || range.length != 2) {
      _fail(errors, '$gPath.range', 'must be [min, max]');
    }
  }
}

/// Validates inputs; returns the number of valid input entries.
int _validateInputs(dynamic node, List<String> errors) {
  const path = 'inputs';
  if (node is! List || node.length != 17) {
    _fail(errors, path, 'must be a list of exactly 17 inputs');
    return node is List ? node.length : 0;
  }
  final indices = <int>{};
  for (var i = 0; i < node.length; i++) {
    final input = node[i];
    final iPath = '$path[$i]';
    _requireMap(input, iPath, errors);
    if (input is! Map) continue;
    if (input['name'] is! String) {
      _fail(errors, '$iPath.name', 'must be a string');
    }
    const groups = ['genome', 'dynamic', 'learned'];
    if (!groups.contains(input['group'])) {
      _fail(errors, '$iPath.group', 'must be one of $groups');
    }
    final index = input['index'];
    if (index is! int || index < 0 || index > 16) {
      _fail(errors, '$iPath.index', 'must be an integer in [0, 16]');
    } else if (!indices.add(index)) {
      _fail(errors, '$iPath.index', 'duplicate input index $index');
    }
    if (input['type'] is! String) {
      _fail(errors, '$iPath.type', 'must be a string');
    }
    final range = input['range'];
    if (range is! List || range.length != 2) {
      _fail(errors, '$iPath.range', 'must be [min, max]');
    }
    final norm = input['normalization'];
    _requireMap(norm, '$iPath.normalization', errors);
    if (norm is Map &&
        !['identity', 'linear', 'sinusoid'].contains(norm['kind'])) {
      _fail(
        errors,
        '$iPath.normalization.kind',
        'must be identity|linear|sinusoid',
      );
    }
  }
  return node.length;
}

void _validateOutputs(dynamic node, List<String> errors) {
  const path = 'outputs';
  if (node is! List || node.length != 9) {
    _fail(errors, path, 'must be a list of exactly 9 outputs');
    return;
  }
  final indices = <int>{};
  for (var i = 0; i < node.length; i++) {
    final output = node[i];
    final oPath = '$path[$i]';
    _requireMap(output, oPath, errors);
    if (output is! Map) continue;
    if (output['name'] is! String) {
      _fail(errors, '$oPath.name', 'must be a string');
    }
    final index = output['index'];
    if (index is! int || index < 0 || index > 8) {
      _fail(errors, '$oPath.index', 'must be an integer in [0, 8]');
    } else if (!indices.add(index)) {
      _fail(errors, '$oPath.index', 'duplicate output index $index');
    }
    const heads = ['softmax', 'sigmoid'];
    if (!heads.contains(output['head'])) {
      _fail(errors, '$oPath.head', 'must be one of $heads');
    }
  }
}

void _validateSimulation(dynamic node, List<String> errors) {
  const path = 'simulation';
  _requireMap(node, path, errors);
  if (node is! Map) return;
  for (final key in ['timestep_seconds', 'lifespan_days']) {
    if (node[key] is! int) {
      _fail(errors, '$path.$key', 'must be an integer');
    }
  }
  for (final key in ['decay', 'evolution', 'offline_catchup']) {
    _requireMap(node[key], '$path.$key', errors);
  }
}

void _validateModel(dynamic node, int inputCount, List<String> errors) {
  const path = 'model';
  _requireMap(node, path, errors);
  if (node is! Map) return;
  if (node['architecture'] != 'mlp') {
    _fail(errors, '$path.architecture', 'must be "mlp"');
  }
  final inputSize = node['input_size'];
  if (inputSize is! int || inputSize != inputCount) {
    _fail(
      errors,
      '$path.input_size',
      'must equal the number of inputs ($inputCount)',
    );
  }
  final heads = node['heads'];
  if (heads is! List || heads.length != 2) {
    _fail(errors, '$path.heads', 'must be a list of exactly 2 heads');
    return;
  }
  var covered = 0;
  for (var i = 0; i < heads.length; i++) {
    final head = heads[i];
    final hPath = '$path.heads[$i]';
    _requireMap(head, hPath, errors);
    if (head is! Map) continue;
    const types = ['softmax', 'sigmoid'];
    if (!types.contains(head['type'])) {
      _fail(errors, '$hPath.type', 'must be one of $types');
    }
    final size = head['size'];
    if (size is! int || size < 1) {
      _fail(errors, '$hPath.size', 'must be a positive integer');
    } else {
      covered += size;
    }
    final indices = head['output_indices'];
    if (indices is! List || indices.length != 2) {
      _fail(errors, '$hPath.output_indices', 'must be [start, end]');
    }
  }
  if (covered != 9) {
    _fail(errors, '$path.heads', 'head sizes must sum to 9 (got $covered)');
  }
}

void _validateDataset(dynamic node, List<String> errors) {
  const path = 'dataset';
  _requireMap(node, path, errors);
  if (node is! Map) return;
  if (node['format'] != 'jsonl') {
    _fail(errors, '$path.format', 'must be "jsonl"');
  }
  if (node['columns_order'] is! String) {
    _fail(errors, '$path.columns_order', 'must be a string');
  }
  if (node['min_samples'] is! int) {
    _fail(errors, '$path.min_samples', 'must be an integer');
  }
  final split = node['train_val_split'];
  if (split is! List || split.length != 2) {
    _fail(errors, '$path.train_val_split', 'must be [train, val]');
  }
}
