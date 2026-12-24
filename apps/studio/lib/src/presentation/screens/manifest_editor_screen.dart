// SPDX-License-Identifier: Apache-2.0

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../blocs/manifest_bloc.dart';
import '../widgets/status_banner.dart';
import '../widgets/weight_slider.dart';

/// Placeholder manifest editor.
///
/// TODO: bind sliders to ManifestBloc EditWeightChanged, show group headers
/// (genome/dynamic/learned) and enable editing once the manifest parser lands.
class ManifestEditorScreen extends StatelessWidget {
  const ManifestEditorScreen({super.key});

  // Mirrors examples/manifests/basic.yaml input order (indices 0-16).
  static const List<String> inputNames = [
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Animon Studio — Manifest')),
      body: Column(
        children: [
          StatusBanner(
              message: 'Manifest editing coming soon', isLoading: false),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: inputNames.length,
              itemBuilder: (context, index) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child:
                      WeightSlider(label: '${index + 1}. ${inputNames[index]}'),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Convenience for tests/preview: wraps the screen with its bloc.
class ManifestEditorHost extends StatelessWidget {
  const ManifestEditorHost({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<ManifestBloc>(
      create: (_) => ManifestBloc()
        ..add(const LoadManifestRequested('examples/manifests/basic.yaml')),
      child: const ManifestEditorScreen(),
    );
  }
}
