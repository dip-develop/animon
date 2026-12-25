// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:animon_core/animon_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studio/src/presentation/blocs/manifest_bloc.dart';
import 'package:studio/src/presentation/blocs/preset_bloc.dart';
import 'package:studio/src/presentation/blocs/simulation_bloc.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('initial states', () {
    test('ManifestBloc starts in initial status with no path', () {
      final state = const ManifestState();
      expect(state.status, ManifestStatus.initial);
      expect(state.manifestPath, isNull);
      expect(state.lastSavedAt, isNull);
      expect(state.manifest, isNull);
      expect(state.issues, isEmpty);
    });

    test('SimulationBloc starts empty with default preview parameters', () {
      final state = const SimulationPreviewState();
      expect(state.status, SimulationPreviewStatus.initial);
      expect(state.curves, isEmpty);
      expect(state.timestepSeconds, 60.0);
      expect(state.durationSeconds, 3600.0);
    });

    test('PresetBloc starts with no presets and no active preset', () {
      final state = const PresetState();
      expect(state.status, PresetStatus.initial);
      expect(state.presets, isEmpty);
      expect(state.activePresetId, isNull);
    });
  });

  group('ManifestBloc', () {
    test('loads the bundled default preset asset and validates it', () async {
      final bloc = ManifestBloc();
      addTearDown(bloc.close);
      final states = <ManifestStatus>[];
      final sub = bloc.stream.listen((s) => states.add(s.status));
      bloc.add(const LoadManifestRequested());
      await pumpEventQueue();
      expect(states,
          containsAllInOrder([ManifestStatus.loading, ManifestStatus.ready]));
      final manifest = bloc.state.manifest;
      expect(manifest, isNotNull);
      expect(manifest!.inputs.length, 17);
      expect(bloc.state.issues, isEmpty);
      await sub.cancel();
    });

    test('missing file on disk produces an error state', () async {
      final bloc = ManifestBloc();
      addTearDown(bloc.close);
      bloc.add(const LoadManifestRequested(path: 'does/not/exist.yaml'));
      await pumpEventQueue();
      expect(bloc.state.status, ManifestStatus.error);
      expect(bloc.state.errorMessage, contains('not found'));
    });

    test('malformed YAML produces an error state', () async {
      final dir = Directory.systemTemp.createTempSync('studio_test');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/broken.yaml';
      File(path).writeAsStringSync('schema_version: [unclosed');
      final bloc = ManifestBloc();
      addTearDown(bloc.close);
      bloc.add(LoadManifestRequested(path: path));
      await pumpEventQueue();
      expect(bloc.state.status, ManifestStatus.error);
      expect(bloc.state.errorMessage, isNotNull);
    });

    test('EditWeightChanged updates the decay coefficient and re-validates',
        () async {
      final bloc = ManifestBloc();
      addTearDown(bloc.close);
      bloc.add(const LoadManifestRequested());
      await pumpEventQueue();
      expect(bloc.state.status, ManifestStatus.ready);

      bloc.add(const EditWeightChanged(
          coefficientId: 'hunger_per_hour.base', value: 0.1));
      await pumpEventQueue();

      final raw = bloc.state.manifest!.simulation.decay.raw;
      final hunger = raw['hunger_per_hour']! as Map<String, Object?>;
      expect(hunger['base'], 0.1);
      // Sibling keys and other coefficients are untouched.
      expect(hunger.containsKey('genome_modifier'), isTrue);
      expect(bloc.state.issues, isEmpty);

      bloc.add(const EditWeightChanged(
          coefficientId: 'happiness_drift.stimuli.play', value: 0.3));
      await pumpEventQueue();
      final happiness = bloc.state.manifest!.simulation.decay
          .raw['happiness_drift']! as Map<String, Object?>;
      final stimuli = happiness['stimuli']! as Map<String, Object?>;
      expect(stimuli['play'], 0.3);
      expect(stimuli['petting'], 0.1);
    });

    test('EditWeightChanged without a loaded manifest is ignored', () async {
      final bloc = ManifestBloc();
      addTearDown(bloc.close);
      bloc.add(const EditWeightChanged(
          coefficientId: 'hunger_per_hour.base', value: 0.1));
      await pumpEventQueue();
      expect(bloc.state.status, ManifestStatus.initial);
    });

    test('ApplyManifestRequested replaces the manifest and re-validates',
        () async {
      final invalid = parseManifestYaml(
          (File('${_repoRoot()}/examples/manifests/basic.yaml')
                  .readAsStringSync())
              .replaceFirst('schema_version: "1.0.0"', 'schema_version: x'));
      final bloc = ManifestBloc();
      addTearDown(bloc.close);
      bloc.add(ApplyManifestRequested(invalid));
      await pumpEventQueue();
      expect(bloc.state.status, ManifestStatus.ready);
      expect(bloc.state.issues, isNotEmpty);
      expect(bloc.state.issues.first.path, 'schema_version');
    });

    test(
        'SaveManifestRequested writes YAML that re-parses to the same '
        'manifest', () async {
      final dir = Directory.systemTemp.createTempSync('studio_save');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/nested/edited.yaml';

      final bloc = ManifestBloc();
      addTearDown(bloc.close);
      bloc.add(const LoadManifestRequested());
      await pumpEventQueue();
      bloc.add(const EditWeightChanged(
          coefficientId: 'hunger_per_hour.base', value: 0.1));
      await pumpEventQueue();

      bloc.add(SaveManifestRequested(path: path));
      // The save performs real file IO; wait for the terminal state instead of
      // draining a fixed number of microtask turns, which can race slow disks.
      final savedState = await bloc.stream
          .firstWhere((s) => s.status != ManifestStatus.saving)
          .timeout(const Duration(seconds: 10));
      expect(savedState.status, ManifestStatus.ready);
      expect(bloc.state.lastSavedAt, isNotNull);

      final saved = parseManifestYaml(File(path).readAsStringSync());
      expect(saved, bloc.state.manifest);
    });

    test('SaveManifestRequested without any path produces an error', () async {
      final bloc = ManifestBloc();
      addTearDown(bloc.close);
      bloc.add(const LoadManifestRequested());
      await pumpEventQueue();
      bloc.add(const SaveManifestRequested());
      await pumpEventQueue();
      expect(bloc.state.status, ManifestStatus.error);
      expect(bloc.state.errorMessage, contains('No save path'));
    });
  });

  group('PresetBloc', () {
    test('LoadPresetsRequested lists the bundled presets', () async {
      final bloc = PresetBloc();
      addTearDown(bloc.close);
      bloc.add(LoadPresetsRequested());
      await pumpEventQueue();
      expect(bloc.state.status, PresetStatus.ready);
      expect(bloc.state.presets, ['default_manifest']);
    });

    test('ApplyPresetRequested parses the asset and forwards the manifest',
        () async {
      Manifest? applied;
      final bloc = PresetBloc(onApply: (m) => applied = m);
      addTearDown(bloc.close);
      bloc.add(const ApplyPresetRequested('default_manifest'));
      await pumpEventQueue();
      expect(bloc.state.activePresetId, 'default_manifest');
      expect(applied, isNotNull);
      expect(applied!.inputs.length, 17);
    });

    test('ApplyPresetRequested with an unknown id reports an error', () async {
      final bloc = PresetBloc();
      addTearDown(bloc.close);
      bloc.add(const ApplyPresetRequested('nope'));
      await pumpEventQueue();
      expect(bloc.state.status, PresetStatus.error);
      expect(bloc.state.errorMessage, contains('nope'));
    });
  });
}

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
