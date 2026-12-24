// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum PresetStatus { initial, loading, ready, error }

@immutable
class PresetState {
  const PresetState({
    this.status = PresetStatus.initial,
    this.presets = const [],
    this.activePresetId,
  });

  final PresetStatus status;

  /// Placeholder: preset identifiers (file stems) under assets/presets/.
  final List<String> presets;
  final String? activePresetId;

  PresetState copyWith(
      {PresetStatus? status, List<String>? presets, String? activePresetId}) {
    return PresetState(
      status: status ?? this.status,
      presets: presets ?? this.presets,
      activePresetId: activePresetId ?? this.activePresetId,
    );
  }
}

sealed class PresetEvent {
  const PresetEvent();
}

class LoadPresetsRequested extends PresetEvent {}

class ApplyPresetRequested extends PresetEvent {
  const ApplyPresetRequested(this.presetId);

  final String presetId;
}

/// TODO: load assets/presets/*.yaml via PresetRepository and apply edits to
/// the manifest bloc.
class PresetBloc extends Bloc<PresetEvent, PresetState> {
  PresetBloc() : super(const PresetState()) {
    on<LoadPresetsRequested>((event, emit) async {
      emit(state.copyWith(status: PresetStatus.loading));
      // TODO: query PresetRepository for available presets.
      await Future<void>.delayed(Duration.zero);
      emit(state.copyWith(status: PresetStatus.ready));
    });
    on<ApplyPresetRequested>((event, emit) {
      // TODO: apply the preset manifest over the current editor state.
      emit(state.copyWith(activePresetId: event.presetId));
    });
  }
}
