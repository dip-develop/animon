// SPDX-License-Identifier: Apache-2.0

import 'package:flutter_test/flutter_test.dart';
import 'package:studio/src/presentation/blocs/manifest_bloc.dart';
import 'package:studio/src/presentation/blocs/preset_bloc.dart';
import 'package:studio/src/presentation/blocs/simulation_bloc.dart';

void main() {
  group('initial states', () {
    test('ManifestBloc starts in initial status with no path', () {
      final state = const ManifestState();
      expect(state.status, ManifestStatus.initial);
      expect(state.manifestPath, isNull);
      expect(state.lastSavedAt, isNull);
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

  test('ManifestBloc emits loading then ready on LoadManifestRequested',
      () async {
    final bloc = ManifestBloc();
    addTearDown(bloc.close);
    final states = <ManifestStatus>[];
    final sub = bloc.stream.listen((s) => states.add(s.status));
    bloc.add(const LoadManifestRequested('examples/manifests/basic.yaml'));
    await Future<void>.delayed(Duration.zero);
    await pumpEventQueue();
    expect(states,
        containsAllInOrder([ManifestStatus.loading, ManifestStatus.ready]));
    expect(bloc.state.manifestPath, 'examples/manifests/basic.yaml');
    await sub.cancel();
  });
}
