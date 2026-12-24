// SPDX-License-Identifier: Apache-2.0

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../blocs/simulation_bloc.dart';
import '../widgets/status_banner.dart';

/// Placeholder curves viewer.
///
/// TODO: render simulation preview curves (hunger/energy/happiness over time)
/// from SimulationBloc once SimulationPreviewService returns real samples,
/// with a legend mapping curve names to input indices.
class CurvesScreen extends StatelessWidget {
  const CurvesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<SimulationBloc>().state;
    return Scaffold(
      appBar: AppBar(title: const Text('Animon Studio — Curves')),
      body: Column(
        children: [
          StatusBanner(
            message: 'No preview data yet — simulator integration pending',
            isLoading: state.status == SimulationPreviewStatus.loading,
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: Theme.of(context).dividerColor),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Center(child: Text('chart area placeholder')),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Convenience for tests/preview: wraps the screen with its bloc.
class CurvesScreenHost extends StatelessWidget {
  const CurvesScreenHost({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<SimulationBloc>(
      create: (_) => SimulationBloc(),
      child: const CurvesScreen(),
    );
  }
}
