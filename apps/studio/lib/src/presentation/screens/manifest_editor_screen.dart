// SPDX-License-Identifier: Apache-2.0

import 'package:animon_core/animon_core.dart' show InputGroup;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/manifest_edits.dart';
import '../blocs/manifest_bloc.dart';
import '../widgets/status_banner.dart';
import '../widgets/weight_slider.dart';

/// Manifest editor driven by the loaded [ManifestState]: input/coefficient
/// lists come from the parsed manifest (names, groups, ranges), validation
/// issues surface in a banner, and decay coefficients are editable via
/// sliders. Input weights stay read-only until the simulation preview lands.
class ManifestEditorScreen extends StatelessWidget {
  const ManifestEditorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Animon Studio — Manifest'),
        actions: [
          BlocBuilder<ManifestBloc, ManifestState>(
            buildWhen: (prev, next) => prev.manifestPath != next.manifestPath,
            builder: (context, state) {
              if (state.manifestPath == null) return const SizedBox.shrink();
              return IconButton(
                icon: const Icon(Icons.save),
                tooltip: 'Save manifest',
                onPressed: () => context
                    .read<ManifestBloc>()
                    .add(const SaveManifestRequested()),
              );
            },
          ),
        ],
      ),
      body: BlocBuilder<ManifestBloc, ManifestState>(
        builder: (context, state) {
          switch (state.status) {
            case ManifestStatus.initial:
            case ManifestStatus.loading:
              return const Center(
                  child: StatusBanner(
                      message: 'Loading manifest…', isLoading: true));
            case ManifestStatus.error:
              return Center(
                  child: StatusBanner(
                      message: state.errorMessage ?? 'Unknown error'));
            case ManifestStatus.ready:
            case ManifestStatus.saving:
              return _EditorBody(state: state);
          }
        },
      ),
    );
  }
}

class _EditorBody extends StatelessWidget {
  const _EditorBody({required this.state});

  final ManifestState state;

  @override
  Widget build(BuildContext context) {
    final manifest = state.manifest;
    if (manifest == null) return const SizedBox.shrink();
    final bloc = context.read<ManifestBloc>();
    return Column(
      children: [
        if (state.issues.isNotEmpty)
          StatusBanner(
              message: '${state.issues.length} validation issue(s): '
                  '${state.issues.take(3).join('; ')}'
                  '${state.issues.length > 3 ? ' …' : ''}'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final group in InputGroup.values) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    '${group.name.toUpperCase()} INPUTS',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                for (final input
                    in manifest.inputs.where((i) => i.group == group))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: WeightSlider(
                      label: '${input.index + 1}. ${input.name}  '
                          '[${input.rangeMin}, ${input.rangeMax}]',
                      value: (input.rangeMin + input.rangeMax) / 2,
                      min: input.rangeMin,
                      max: input.rangeMax,
                    ),
                  ),
              ],
              const Divider(height: 32),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('SIMULATION COEFFICIENTS (editable)',
                    style: Theme.of(context).textTheme.labelLarge),
              ),
              for (final coefficient in kEditableCoefficients)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Builder(builder: (context) {
                    final value = coefficientValue(manifest, coefficient.path);
                    return WeightSlider(
                      label: '${coefficient.label}: '
                          '${(value ?? coefficient.min).toStringAsFixed(3)}',
                      value: value ?? coefficient.min,
                      min: coefficient.min,
                      max: coefficient.max,
                      enabled: value != null &&
                          state.status != ManifestStatus.saving,
                      onChanged: (v) => bloc.add(EditWeightChanged(
                          coefficientId: coefficient.id, value: v)),
                    );
                  }),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Convenience for tests/preview: wraps the screen with its bloc loading the
/// bundled default preset asset.
class ManifestEditorHost extends StatelessWidget {
  const ManifestEditorHost({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<ManifestBloc>(
      create: (_) => ManifestBloc()..add(const LoadManifestRequested()),
      child: const ManifestEditorScreen(),
    );
  }
}
