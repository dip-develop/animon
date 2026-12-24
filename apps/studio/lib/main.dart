// SPDX-License-Identifier: Apache-2.0

// TODO: migrate to package:material_ui once stable.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Animon studio entry point (placeholder).
///
/// TODO: wire up BLoC/Cubit layers — presentation → domain → simulation/data,
/// with instance management, dataset export and training triggers.
void main() {
  runApp(const StudioApp());
}

class StudioApp extends StatelessWidget {
  const StudioApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Animon Studio',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const PlaceholderScreen(),
    );
  }
}

class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: Text('Animon Studio — coming soon')),
    );
  }
}
