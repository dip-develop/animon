// SPDX-License-Identifier: Apache-2.0

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'src/presentation/blocs/manifest_bloc.dart';
import 'src/presentation/blocs/preset_bloc.dart';
import 'src/presentation/blocs/simulation_bloc.dart';
import 'src/presentation/screens/curves_screen.dart';
import 'src/presentation/screens/export_screen.dart';
import 'src/presentation/screens/manifest_editor_screen.dart';

/// Animon Studio app root: bloc wiring + dark theme.
class StudioApp extends StatelessWidget {
  const StudioApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<ManifestBloc>(
            create: (_) => ManifestBloc()..add(const LoadManifestRequested())),
        BlocProvider<SimulationBloc>(create: (_) => SimulationBloc()),
        BlocProvider<PresetBloc>(
          create: (context) => PresetBloc(
            // Minimal coupling: the callback forwards parsed presets into
            // ManifestBloc instead of PresetBloc holding a bloc reference.
            onApply: (manifest) => context
                .read<ManifestBloc>()
                .add(ApplyManifestRequested(manifest)),
          )..add(LoadPresetsRequested()),
        ),
      ],
      child: MaterialApp(
        title: 'Animon Studio',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF26C6DA), brightness: Brightness.dark),
          useMaterial3: true,
        ),
        home: const AnimonShell(),
      ),
    );
  }
}

/// Shell screen hosting the three studio destinations via bottom navigation.
class AnimonShell extends StatefulWidget {
  const AnimonShell({super.key});

  @override
  State<AnimonShell> createState() => _AnimonShellState();
}

class _AnimonShellState extends State<AnimonShell> {
  int _index = 0;

  static const _screens = [
    ManifestEditorScreen(),
    CurvesScreen(),
    ExportScreen()
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.tune), label: 'Manifest'),
          NavigationDestination(icon: Icon(Icons.show_chart), label: 'Curves'),
          NavigationDestination(icon: Icon(Icons.download), label: 'Export'),
        ],
      ),
    );
  }
}
