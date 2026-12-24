// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum SimulationPreviewStatus { initial, loading, ready, error }

@immutable
class SimulationPreviewState {
  const SimulationPreviewState({
    this.status = SimulationPreviewStatus.initial,
    this.timestepSeconds = 60.0,
    this.durationSeconds = 3600.0,
    this.curves = const [],
  });

  final SimulationPreviewStatus status;
  final double timestepSeconds;
  final double durationSeconds;

  /// Placeholder: list of curve series (name -> samples) once the simulator lands.
  final List<String> curves;

  SimulationPreviewState copyWith({
    SimulationPreviewStatus? status,
    double? timestepSeconds,
    double? durationSeconds,
    List<String>? curves,
  }) {
    return SimulationPreviewState(
      status: status ?? this.status,
      timestepSeconds: timestepSeconds ?? this.timestepSeconds,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      curves: curves ?? this.curves,
    );
  }
}

sealed class SimulationEvent {
  const SimulationEvent();
}

class RunPreviewRequested extends SimulationEvent {}

class PreviewParametersChanged extends SimulationEvent {
  const PreviewParametersChanged(
      {required this.timestepSeconds, required this.durationSeconds});

  final double timestepSeconds;
  final double durationSeconds;
}

/// TODO: run real previews through SimulationPreviewService (animon_core bridge).
class SimulationBloc extends Bloc<SimulationEvent, SimulationPreviewState> {
  SimulationBloc() : super(const SimulationPreviewState()) {
    on<RunPreviewRequested>((event, emit) async {
      emit(state.copyWith(status: SimulationPreviewStatus.loading));
      // TODO: call SimulationPreviewService.preview with current parameters.
      await Future<void>.delayed(Duration.zero);
      emit(state.copyWith(status: SimulationPreviewStatus.ready));
    });
    on<PreviewParametersChanged>((event, emit) {
      emit(state.copyWith(
          timestepSeconds: event.timestepSeconds,
          durationSeconds: event.durationSeconds));
    });
  }
}
