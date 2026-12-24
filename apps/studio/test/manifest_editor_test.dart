// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

import 'package:animon_core/animon_core.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studio/src/data/manifest_io.dart';
import 'package:studio/src/presentation/blocs/manifest_bloc.dart';
import 'package:studio/src/presentation/screens/manifest_editor_screen.dart';
import 'package:studio/src/presentation/widgets/status_banner.dart';

/// Serves the repo's basic.yaml from memory instead of rootBundle; repeated
/// real asset loads across widget tests are flaky under fake async.
class _FixtureManifestIo extends ManifestIo {
  _FixtureManifestIo(this.source);

  final String source;

  @override
  Future<String> loadAsset(String assetName) async => source;
}

String _basicYaml() {
  var dir = Directory.current;
  while (!Directory('${dir.path}/examples').existsSync()) {
    final parent = dir.parent;
    if (parent.path == dir.path) {
      throw StateError('Could not locate repo root from ${Directory.current}');
    }
    dir = parent;
  }
  return File('${dir.path}/examples/manifests/basic.yaml').readAsStringSync();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Tall surface so every list row is built (the viewport culls offscreen
  // children of the ListView).
  void useTallSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(1000, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> pumpEditorWithRealAsset(WidgetTester tester) async {
    useTallSurface(tester);
    await tester.pumpWidget(const MaterialApp(home: ManifestEditorHost()));
    // The default preset loads from a real asset file, so pump real async
    // work until the bloc is ready — the loading spinner animates forever
    // under fake async and pumpAndSettle would time out.
    for (var i = 0; i < 100; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump();
      final bloc = BlocProvider.of<ManifestBloc>(
          tester.element(find.byType(ManifestEditorScreen)));
      if (bloc.state.status == ManifestStatus.ready) return;
    }
    fail('manifest did not reach ready status');
  }

  Future<ManifestBloc> pumpEditorWithFixture(WidgetTester tester) async {
    useTallSurface(tester);
    final bloc = ManifestBloc(io: _FixtureManifestIo(_basicYaml()))
      ..add(const LoadManifestRequested());
    addTearDown(bloc.close);
    await tester.pumpWidget(MaterialApp(
      home: BlocProvider.value(
        value: bloc,
        child: const ManifestEditorScreen(),
      ),
    ));
    for (var i = 0; i < 20 && bloc.state.status != ManifestStatus.ready; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump();
    }
    expect(bloc.state.status, ManifestStatus.ready);
    return bloc;
  }

  testWidgets('editor lists the 17 real input names from the parsed manifest',
      (tester) async {
    await pumpEditorWithRealAsset(tester);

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
    for (final name in names) {
      expect(find.textContaining('$name  ['), findsOneWidget,
          reason: 'input $name missing from editor');
    }
    expect(find.text('GENOME INPUTS'), findsOneWidget);
    expect(find.text('DYNAMIC INPUTS'), findsOneWidget);
    expect(find.text('LEARNED INPUTS'), findsOneWidget);
  });

  testWidgets('valid manifest shows no validation banner', (tester) async {
    await pumpEditorWithFixture(tester);
    expect(find.byType(StatusBanner), findsNothing);
  });

  testWidgets('invalid manifest surfaces validation issues in a banner',
      (tester) async {
    // schema_version 'x' fails semver validation; everything else stays valid.
    final invalid = parseManifestYaml(_basicYaml()
        .replaceFirst('schema_version: "1.0.0"', 'schema_version: x'));
    await tester.pumpWidget(MaterialApp(
      home: BlocProvider.value(
        value: ManifestBloc()..add(ApplyManifestRequested(invalid)),
        child: const ManifestEditorScreen(),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(StatusBanner), findsOneWidget);
    expect(find.textContaining('schema_version'), findsWidgets);
  });

  testWidgets('dragging the hunger coefficient slider updates manifest state',
      (tester) async {
    final bloc = await pumpEditorWithFixture(tester);

    final sliders = tester.widgetList<Slider>(find.byType(Slider)).toList();
    final hunger = sliders
        .firstWhere((s) => s.value == 0.04 && s.max == 0.2 && s.min == 0.0);
    await tester.drag(find.byWidget(hunger), const Offset(60, 0));
    await tester.pumpAndSettle();

    expect(find.textContaining('Hunger rate (base): 0.040'), findsNothing);
    final raw = bloc.state.manifest!.simulation.decay.raw['hunger_per_hour']!
        as Map<String, Object?>;
    expect(raw['base'], isNot(0.04));
  });

  testWidgets('coefficient edit through the bloc updates the slider label',
      (tester) async {
    final bloc = await pumpEditorWithFixture(tester);
    bloc.add(const EditWeightChanged(
        coefficientId: 'happiness_drift.stimuli.neglect_penalty', value: -0.1));
    await tester.pumpAndSettle();

    expect(find.textContaining('Happiness stimulus: neglect penalty: -0.100'),
        findsOneWidget);
  });
}
