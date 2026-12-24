// SPDX-License-Identifier: Apache-2.0

import 'manifest_yaml.dart';

// Typed, immutable representation of an Animon manifest (see
// schemas/manifest.schema.json). Parsed by `parseManifestYaml` /
// `parseManifestJson` in manifest_loader.dart; semantically checked by
// `validateManifest` in validator.dart.

enum InputGroup { genome, dynamic, learned }

enum InputValueType { float, int, bool }

enum NormalizationKind { identity, linear, sinusoid }

enum HeadType { softmax, sigmoid }

class Manifest {
  const Manifest({
    required this.schemaVersion,
    required this.genome,
    required this.inputs,
    required this.outputs,
    required this.simulation,
    required this.model,
    required this.dataset,
    this.manifestId,
    this.description,
  });

  final String schemaVersion;
  final String? manifestId;
  final String? description;
  final GenomeSpec genome;
  final List<InputSpec> inputs;
  final List<OutputSpec> outputs;
  final SimulationSpec simulation;
  final ModelSpec model;
  final DatasetSpec dataset;

  /// Serializes this manifest back to YAML; re-parsing the result yields an
  /// equal [Manifest] (comments are not preserved).
  String toYaml() => manifestToYaml(this);

  @override
  bool operator ==(Object other) =>
      other is Manifest &&
      other.schemaVersion == schemaVersion &&
      other.manifestId == manifestId &&
      other.description == description &&
      other.genome == genome &&
      seqEquals(other.inputs, inputs) &&
      seqEquals(other.outputs, outputs) &&
      other.simulation == simulation &&
      other.model == model &&
      other.dataset == dataset;

  @override
  int get hashCode => Object.hash(
        schemaVersion,
        manifestId,
        description,
        genome,
        seqHash(inputs),
        seqHash(outputs),
        simulation,
        model,
        dataset,
      );

  @override
  String toString() => 'Manifest(schemaVersion: $schemaVersion, '
      'genome: ${genome.genes.length} genes, inputs: ${inputs.length}, '
      'outputs: ${outputs.length}, model: ${model.architecture})';
}

class GenomeSpec {
  const GenomeSpec({required this.fixedAtBirth, required this.genes});

  final bool fixedAtBirth;
  final List<GeneSpec> genes;

  @override
  bool operator ==(Object other) =>
      other is GenomeSpec &&
      other.fixedAtBirth == fixedAtBirth &&
      seqEquals(other.genes, genes);

  @override
  int get hashCode => Object.hash(fixedAtBirth, seqHash(genes));

  @override
  String toString() => 'GenomeSpec(fixedAtBirth: $fixedAtBirth, '
      'genes: ${genes.map((g) => g.name).join(', ')})';
}

class GeneSpec {
  const GeneSpec({
    required this.name,
    required this.index,
    required this.rangeMin,
    required this.rangeMax,
  });

  final String name;
  final int index;
  final double rangeMin;
  final double rangeMax;

  @override
  bool operator ==(Object other) =>
      other is GeneSpec &&
      other.name == name &&
      other.index == index &&
      other.rangeMin == rangeMin &&
      other.rangeMax == rangeMax;

  @override
  int get hashCode => Object.hash(name, index, rangeMin, rangeMax);

  @override
  String toString() => 'GeneSpec($name, index: $index, '
      'range: [$rangeMin, $rangeMax])';
}

class InputSpec {
  const InputSpec({
    required this.name,
    required this.group,
    required this.index,
    required this.type,
    required this.rangeMin,
    required this.rangeMax,
    required this.normalization,
    this.params = const {},
    this.derivedFrom,
    this.rawUnit,
  });

  final String name;
  final InputGroup group;
  final int index;
  final InputValueType type;
  final double rangeMin;
  final double rangeMax;
  final NormalizationKind normalization;

  /// Parameters for non-identity normalizations (e.g. full_scale_hours).
  final Map<String, Object?> params;
  final String? derivedFrom;
  final String? rawUnit;

  @override
  bool operator ==(Object other) =>
      other is InputSpec &&
      other.name == name &&
      other.group == group &&
      other.index == index &&
      other.type == type &&
      other.rangeMin == rangeMin &&
      other.rangeMax == rangeMax &&
      other.normalization == normalization &&
      mapEquals(other.params, params) &&
      other.derivedFrom == derivedFrom &&
      other.rawUnit == rawUnit;

  @override
  int get hashCode => Object.hash(
        name,
        group,
        index,
        type,
        rangeMin,
        rangeMax,
        normalization,
        mapHash(params),
        derivedFrom,
        rawUnit,
      );

  @override
  String toString() => 'InputSpec($name, ${group.name}, index: $index, '
      'range: [$rangeMin, $rangeMax], normalization: ${normalization.name})';
}

class OutputSpec {
  const OutputSpec({
    required this.name,
    required this.index,
    required this.head,
    this.rangeMin,
    this.rangeMax,
  });

  final String name;
  final int index;
  final HeadType head;
  final double? rangeMin;
  final double? rangeMax;

  @override
  bool operator ==(Object other) =>
      other is OutputSpec &&
      other.name == name &&
      other.index == index &&
      other.head == head &&
      other.rangeMin == rangeMin &&
      other.rangeMax == rangeMax;

  @override
  int get hashCode => Object.hash(name, index, head, rangeMin, rangeMax);

  @override
  String toString() => 'OutputSpec($name, ${head.name}, index: $index)';
}

class SimulationSpec {
  const SimulationSpec({
    required this.timestepSeconds,
    required this.lifespanDays,
    required this.decay,
    required this.evolution,
    required this.offlineCatchup,
  });

  final int timestepSeconds;
  final int lifespanDays;
  final DecaySpec decay;
  final EvolutionSpec evolution;
  final OfflineCatchupSpec offlineCatchup;

  @override
  bool operator ==(Object other) =>
      other is SimulationSpec &&
      other.timestepSeconds == timestepSeconds &&
      other.lifespanDays == lifespanDays &&
      other.decay == decay &&
      other.evolution == evolution &&
      other.offlineCatchup == offlineCatchup;

  @override
  int get hashCode => Object.hash(
      timestepSeconds, lifespanDays, decay, evolution, offlineCatchup);

  @override
  String toString() => 'SimulationSpec(timestep: ${timestepSeconds}s, '
      'lifespan: ${lifespanDays}d, stages: ${evolution.stages.length})';
}

/// The decay block is free-form in the schema; [raw] preserves it verbatim.
class DecaySpec {
  const DecaySpec({required this.raw});

  final Map<String, Object?> raw;

  @override
  bool operator ==(Object other) =>
      other is DecaySpec && mapEquals(other.raw, raw);

  @override
  int get hashCode => mapHash(raw);

  @override
  String toString() => 'DecaySpec(${raw.keys.join(', ')})';
}

class EvolutionSpec {
  const EvolutionSpec({required this.stages, required this.archetypes});

  final List<StageSpec> stages;
  final Map<String, ArchetypeSpec> archetypes;

  @override
  bool operator ==(Object other) =>
      other is EvolutionSpec &&
      seqEquals(other.stages, stages) &&
      mapEquals(other.archetypes, archetypes);

  @override
  int get hashCode => Object.hash(seqHash(stages), mapHash(archetypes));

  @override
  String toString() =>
      'EvolutionSpec(stages: ${stages.map((s) => s.name).join(', ')}, '
      'archetypes: ${archetypes.keys.join(', ')})';
}

class StageSpec {
  const StageSpec({
    required this.name,
    required this.ageFractionMin,
    required this.ageFractionMax,
  });

  final String name;
  final double ageFractionMin;
  final double ageFractionMax;

  @override
  bool operator ==(Object other) =>
      other is StageSpec &&
      other.name == name &&
      other.ageFractionMin == ageFractionMin &&
      other.ageFractionMax == ageFractionMax;

  @override
  int get hashCode => Object.hash(name, ageFractionMin, ageFractionMax);

  @override
  String toString() =>
      'StageSpec($name, age: [$ageFractionMin, $ageFractionMax])';
}

class ArchetypeSpec {
  const ArchetypeSpec({required this.name, required this.traits});

  final String name;

  /// Trait profile values (e.g. "high", "fast").
  final Map<String, Object?> traits;

  @override
  bool operator ==(Object other) =>
      other is ArchetypeSpec &&
      other.name == name &&
      mapEquals(other.traits, traits);

  @override
  int get hashCode => Object.hash(name, mapHash(traits));

  @override
  String toString() =>
      'ArchetypeSpec($name, traits: ${traits.keys.join(', ')})';
}

class OfflineCatchupSpec {
  const OfflineCatchupSpec({
    required this.enabled,
    required this.source,
    required this.maxStepsPerBoot,
  });

  final bool enabled;
  final String source;
  final int maxStepsPerBoot;

  @override
  bool operator ==(Object other) =>
      other is OfflineCatchupSpec &&
      other.enabled == enabled &&
      other.source == source &&
      other.maxStepsPerBoot == maxStepsPerBoot;

  @override
  int get hashCode => Object.hash(enabled, source, maxStepsPerBoot);

  @override
  String toString() => 'OfflineCatchupSpec(enabled: $enabled, source: $source, '
      'maxStepsPerBoot: $maxStepsPerBoot)';
}

class ModelSpec {
  const ModelSpec({
    required this.architecture,
    required this.inputSize,
    required this.hiddenLayers,
    required this.heads,
    required this.quantization,
  });

  final String architecture;
  final int inputSize;
  final List<int> hiddenLayers;
  final List<HeadSpec> heads;
  final QuantizationSpec quantization;

  @override
  bool operator ==(Object other) =>
      other is ModelSpec &&
      other.architecture == architecture &&
      other.inputSize == inputSize &&
      seqEquals(other.hiddenLayers, hiddenLayers) &&
      seqEquals(other.heads, heads) &&
      other.quantization == quantization;

  @override
  int get hashCode => Object.hash(architecture, inputSize,
      seqHash(hiddenLayers), seqHash(heads), quantization);

  @override
  String toString() => 'ModelSpec($architecture, input: $inputSize, '
      'hidden: $hiddenLayers, heads: ${heads.length})';
}

class HeadSpec {
  const HeadSpec({
    required this.type,
    required this.size,
    required this.outputIndices,
  });

  final HeadType type;
  final int size;

  /// Inclusive [start, end] range of output indices this head covers.
  final List<int> outputIndices;

  @override
  bool operator ==(Object other) =>
      other is HeadSpec &&
      other.type == type &&
      other.size == size &&
      seqEquals(other.outputIndices, outputIndices);

  @override
  int get hashCode => Object.hash(type, size, seqHash(outputIndices));

  @override
  String toString() => 'HeadSpec(${type.name}, size: $size, '
      'indices: $outputIndices)';
}

class QuantizationSpec {
  const QuantizationSpec({required this.format, required this.targetRuntime});

  final String format;
  final String targetRuntime;

  @override
  bool operator ==(Object other) =>
      other is QuantizationSpec &&
      other.format == format &&
      other.targetRuntime == targetRuntime;

  @override
  int get hashCode => Object.hash(format, targetRuntime);

  @override
  String toString() => 'QuantizationSpec($format -> $targetRuntime)';
}

class DatasetSpec {
  const DatasetSpec({
    required this.format,
    required this.columnsOrder,
    required this.minSamples,
    required this.trainValSplit,
  });

  final String format;
  final String columnsOrder;
  final int minSamples;
  final List<double> trainValSplit;

  @override
  bool operator ==(Object other) =>
      other is DatasetSpec &&
      other.format == format &&
      other.columnsOrder == columnsOrder &&
      other.minSamples == minSamples &&
      seqEquals(other.trainValSplit, trainValSplit);

  @override
  int get hashCode =>
      Object.hash(format, columnsOrder, minSamples, seqHash(trainValSplit));

  @override
  String toString() => 'DatasetSpec($format, minSamples: $minSamples, '
      'split: $trainValSplit)';
}

/// Deep equality for parsed manifest nodes (lists, maps of scalars, scalars).
bool seqEquals(Object? a, Object? b) {
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!seqEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !seqEquals(a[key], b[key])) return false;
    }
    return true;
  }
  return a == b;
}

int seqHash(Object? value) {
  if (value is List) return Object.hashAll(value.map(seqHash));
  if (value is Map) return mapHash(value);
  return value.hashCode;
}

bool mapEquals(Map<Object?, Object?>? a, Map<Object?, Object?>? b) {
  if (a == null || b == null) return a == null && b == null;
  if (a.length != b.length) return false;
  for (final key in a.keys) {
    if (!b.containsKey(key) || !seqEquals(a[key], b[key])) return false;
  }
  return true;
}

int mapHash(Map<Object?, Object?>? value) {
  if (value == null) return 0;
  final keys = value.keys.toList()..sort();
  return Object.hashAll(keys.map((k) => Object.hash(k, seqHash(value[k]))));
}
