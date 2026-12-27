// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:animon_core/animon_core.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

/// Resolves the repo root by walking up from the test's working directory
/// (packages/animon_core under `dart test`) until examples/ is found.
String _repoRoot() {
  var dir = Directory.current;
  while (!Directory('${dir.path}/examples').existsSync()) {
    final parent = dir.parent;
    if (parent.path == dir.path) {
      throw StateError('Could not locate repo root from ${Directory.current}');
    }
    dir = parent;
  }
  return dir.path;
}

String _canonicalYaml() =>
    File('${_repoRoot()}/examples/manifests/basic.yaml').readAsStringSync();

Map<dynamic, dynamic> _canonicalMap() =>
    Map<dynamic, dynamic>.from(loadYaml(_canonicalYaml()) as Map);

void main() {
  group('golden: examples/manifests/basic.yaml', () {
    late Manifest manifest;

    setUpAll(() {
      manifest = parseManifestYaml(_canonicalYaml());
    });

    test('parses and validates without issues', () {
      final report = validateManifest(manifest);
      expect(report.issues, isEmpty, reason: report.issues.join('\n'));
    });

    test('has schema version 1.0.0', () {
      expect(manifest.schemaVersion, '1.0.0');
    });

    test('all 17 inputs with expected names, order and groups', () {
      expect(manifest.inputs.length, 17);
      const names = [
        'species_id',
        'temperament',
        'stubbornness',
        'empathy',
        'metabolism',
        'curiosity',
        'age',
        'hunger',
        'energy',
        'health',
        'hygiene',
        'happiness',
        'stress',
        'discipline',
        'trust',
        'time_since_interaction',
        'circadian_offset',
      ];
      expect(manifest.inputs.map((i) => i.name), names);
      for (var i = 0; i < 17; i++) {
        expect(manifest.inputs[i].index, i);
        final expectedGroup = switch (i) {
          <= 5 => InputGroup.genome,
          <= 12 => InputGroup.dynamic,
          _ => InputGroup.learned,
        };
        expect(manifest.inputs[i].group, expectedGroup,
            reason: 'input $i (${names[i]})');
      }
    });

    test('input ranges are [0,1] except circadian_offset [-1,1]', () {
      for (final input in manifest.inputs) {
        if (input.name == 'circadian_offset') {
          expect(input.rangeMin, -1.0);
          expect(input.rangeMax, 1.0);
        } else {
          expect(input.rangeMin, 0.0, reason: input.name);
          expect(input.rangeMax, 1.0, reason: input.name);
        }
      }
    });

    test('genome has 6 genes matching the first six inputs', () {
      expect(manifest.genome.fixedAtBirth, isTrue);
      expect(manifest.genome.genes.length, 6);
      for (var i = 0; i < 6; i++) {
        expect(manifest.genome.genes[i].name, manifest.inputs[i].name);
        expect(manifest.genome.genes[i].index, i);
      }
    });

    test('9 outputs: softmax over actions, sigmoid scalars', () {
      expect(manifest.outputs.length, 9);
      const actionNames = [
        'feed',
        'play',
        'sleep',
        'clean',
        'discipline_check',
        'soothe',
        'idle',
      ];
      for (var i = 0; i < 7; i++) {
        expect(manifest.outputs[i].name, actionNames[i]);
        expect(manifest.outputs[i].head, HeadType.softmax);
        expect(manifest.outputs[i].index, i);
      }
      expect(manifest.outputs[7].name, 'urgency');
      expect(manifest.outputs[7].head, HeadType.sigmoid);
      expect(manifest.outputs[8].name, 'mood_valence');
      expect(manifest.outputs[8].head, HeadType.sigmoid);
    });

    test('key simulation values', () {
      final sim = manifest.simulation;
      expect(sim.timestepSeconds, 60);
      expect(sim.lifespanDays, 365);
      expect(sim.offlineCatchup.enabled, isTrue);
      expect(sim.offlineCatchup.source, 'rtc');
      expect(sim.offlineCatchup.maxStepsPerBoot, 8640);

      final stages = sim.evolution.stages;
      expect(stages.map((s) => s.name), ['baby', 'teen', 'adult', 'sage']);
      expect(stages[0].ageFractionMin, 0.0);
      expect(stages[0].ageFractionMax, 0.15);
      expect(stages[1].ageFractionMin, 0.15);
      expect(stages[1].ageFractionMax, 0.40);
      expect(stages[2].ageFractionMin, 0.40);
      expect(stages[2].ageFractionMax, 0.80);
      expect(stages[3].ageFractionMin, 0.80);
      expect(stages[3].ageFractionMax, 1.0);

      expect(sim.evolution.archetypes.keys,
          ['companion', 'rebel', 'anxious', 'disciplined']);
    });

    test('model block', () {
      expect(manifest.model.architecture, 'mlp');
      expect(manifest.model.inputSize, 17);
      expect(manifest.model.hiddenLayers, [32, 32]);
      expect(manifest.model.heads.length, 2);
      expect(manifest.model.heads[0].type, HeadType.softmax);
      expect(manifest.model.heads[0].size, 7);
      expect(manifest.model.heads[1].type, HeadType.sigmoid);
      expect(manifest.model.heads[1].size, 2);
      expect(manifest.model.quantization.format, 'int8');
      expect(manifest.model.quantization.targetRuntime, 'tflm');
    });

    test('dataset block', () {
      expect(manifest.dataset.format, 'jsonl');
      expect(manifest.dataset.minSamples, 10000);
      expect(manifest.dataset.trainValSplit, [0.9, 0.1]);
    });
  });

  group('negative: parsing', () {
    test('missing schema_version throws ParseManifestException', () {
      final doc = _canonicalMap()..remove('schema_version');
      expect(
        () => manifestFromMap(doc),
        throwsA(isA<ParseManifestException>()
            .having((e) => e.message, 'message', contains('schema_version'))),
      );
    });

    test('wrong type for timestep_seconds throws', () {
      final doc = _canonicalMap();
      doc['simulation'] = Map.of(doc['simulation'] as Map)
        ..['timestep_seconds'] = 'fast';
      expect(
        () => manifestFromMap(doc),
        throwsA(isA<ParseManifestException>()),
      );
    });

    test('unknown normalization kind throws', () {
      final doc = _canonicalMap();
      final inputs =
          (doc['inputs'] as List).map((e) => Map.of(e as Map)).toList();
      inputs[0]['normalization'] = {'kind': 'magic'};
      doc['inputs'] = inputs;
      expect(
        () => manifestFromMap(doc),
        throwsA(isA<ParseManifestException>().having(
            (e) => e.message, 'message', contains('normalization.kind'))),
      );
    });

    test('invalid target_runtime throws', () {
      for (final value in ['tflm|espdl', 'onnx']) {
        final doc = _canonicalMap();
        doc['model'] = Map.of(doc['model'] as Map)
          ..['quantization'] = {'format': 'int8', 'target_runtime': value};
        expect(
          () => manifestFromMap(doc),
          throwsA(isA<ParseManifestException>().having((e) => e.message,
              'message', contains('model.quantization.target_runtime'))),
        );
      }
    });
  });

  group('negative: validation', () {
    Manifest manifestWithMutatedInputs(void Function(List<Map>) mutate) {
      final doc = _canonicalMap();
      final inputs =
          (doc['inputs'] as List).map((e) => Map.of(e as Map)).toList();
      mutate(inputs);
      doc['inputs'] = inputs;
      return manifestFromMap(doc);
    }

    test('duplicate input index is reported', () {
      final manifest = manifestWithMutatedInputs((inputs) {
        inputs[1]['index'] = 0; // collide with species_id
      });
      final issues = validateManifest(manifest).issues;
      expect(
        issues.map((i) => '$i'),
        contains('inputs[1].index: duplicate input index 0'),
      );
    });

    test('missing input index is reported', () {
      final manifest = manifestWithMutatedInputs((inputs) {
        inputs.removeAt(3); // empathy gone; indices no longer contiguous
      });
      final issues = validateManifest(manifest).issues;
      expect(
          issues.map((i) => '$i'), contains('inputs: missing input index 3'));
    });

    test('softmax head wrong size is reported', () {
      final doc = _canonicalMap();
      final model = Map.of(doc['model'] as Map);
      final heads =
          (model['heads'] as List).map((e) => Map.of(e as Map)).toList();
      heads[0]['size'] = 6;
      model['heads'] = heads;
      doc['model'] = model;
      final issues = validateManifest(manifestFromMap(doc)).issues;
      expect(
        issues.map((i) => '$i'),
        contains('model.heads: head sizes must sum to 9 (got 8)'),
      );
    });

    test('circadian range violation is reported', () {
      final doc = _canonicalMap();
      final inputs =
          (doc['inputs'] as List).map((e) => Map.of(e as Map)).toList();
      inputs[16]['range'] = [0.0, 1.0]; // circadian_offset must span [-1, 1]
      doc['inputs'] = inputs;
      final issues = validateManifest(manifestFromMap(doc)).issues;
      expect(
        issues.map((i) => '$i'),
        contains('inputs[16].range: circadian_offset range must be [-1, 1], '
            'got [0.0, 1.0]'),
      );
    });

    test('non-circadian input outside [0,1] is reported', () {
      final manifest = manifestWithMutatedInputs((inputs) {
        inputs[7]['range'] = [-1.0, 1.0]; // hunger
      });
      final issues = validateManifest(manifest).issues;
      expect(
        issues.map((i) => '$i'),
        contains(
            'inputs[7].range: range must be within [0, 1], got [-1.0, 1.0]'),
      );
    });

    test('genome/input name mismatch is reported', () {
      final doc = _canonicalMap();
      final genes = (doc['genome']['genes'] as List)
          .map((e) => Map.of(e as Map))
          .toList();
      genes[2]['name'] = 'renamed_gene';
      doc['genome'] = Map.of(doc['genome'] as Map)..['genes'] = genes;
      final issues = validateManifest(manifestFromMap(doc)).issues;
      expect(
        issues.map((i) => '$i'),
        contains('genome.genes[2].name: must match first six inputs by name '
            '(expected "renamed_gene", got "stubbornness")'),
      );
    });

    test('bad schema_version shape is reported', () {
      final doc = _canonicalMap()..['schema_version'] = '1.0';
      final issues = validateManifest(manifestFromMap(doc)).issues;
      expect(
        issues.map((i) => '$i'),
        contains('schema_version: must be semver-shaped (X.Y.Z), got "1.0"'),
      );
    });

    test('model.input_size mismatch is reported', () {
      final doc = _canonicalMap();
      doc['model'] = Map.of(doc['model'] as Map)..['input_size'] = 16;
      final issues = validateManifest(manifestFromMap(doc)).issues;
      expect(
        issues.map((i) => '$i'),
        contains(
            'model.input_size: must equal the number of inputs (17), got 16'),
      );
    });

    test('empty hidden_layers is reported', () {
      final doc = _canonicalMap();
      doc['model'] = Map.of(doc['model'] as Map)..['hidden_layers'] = <int>[];
      final issues = validateManifest(manifestFromMap(doc)).issues;
      expect(
        issues.map((i) => '$i'),
        contains('model.hidden_layers: must not be empty'),
      );
    });
  });
}
