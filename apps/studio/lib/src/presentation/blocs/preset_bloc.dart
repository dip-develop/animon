// SPDX-License-Identifier: Apache-2.0

import 'package:animon_core/animon_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/preset_repository.dart';

enum PresetStatus { initial, loading, ready, error }

@immutable
class PresetState {
  const PresetState({
    this.status = PresetStatus.initial,
    this.presets = const [],
    this.activePresetId,
    this.errorMessage,
  });

  final PresetStatus status;

  /// Preset identifiers (file stems) under assets/presets/.
  final List<String> presets;
  final String? activePresetId;
  final String? errorMessage;

  PresetState copyWith({
    PresetStatus? status,
    List<String>? presets,
    String? activePresetId,
    String? errorMessage,
  }) {
    return PresetState(
      status: status ?? this.status,
      presets: presets ?? this.presets,
      activePresetId: activePresetId ?? this.activePresetId,
      errorMessage: errorMessage ?? this.errorMessage,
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

/// Lists bundled presets and applies them over the editor.
///
/// Coupling to ManifestBloc is deliberately minimal: [onApply] is a callback
/// the app root wires to `ManifestBloc.add(ApplyManifestRequested(...))`, so
/// this bloc never holds a reference to another bloc.
class PresetBloc extends Bloc<PresetEvent, PresetState> {
  PresetBloc({PresetRepository? repository, void Function(Manifest)? onApply})
      : _repository = repository ?? const PresetRepository(),
        _onApply = onApply,
        super(const PresetState()) {
    on<LoadPresetsRequested>(_load);
    on<ApplyPresetRequested>(_apply);
  }

  final PresetRepository _repository;
  final void Function(Manifest)? _onApply;

  Future<void> _load(
      LoadPresetsRequested event, Emitter<PresetState> emit) async {
    emit(state.copyWith(status: PresetStatus.loading));
    try {
      final presets = await _repository.listPresets();
      emit(PresetState(status: PresetStatus.ready, presets: presets));
    } catch (e) {
      emit(state.copyWith(
          status: PresetStatus.error, errorMessage: 'Failed to list: $e'));
    }
  }

  Future<void> _apply(
      ApplyPresetRequested event, Emitter<PresetState> emit) async {
    try {
      final manifest = await _repository.loadPreset(event.presetId);
      _onApply?.call(manifest);
      emit(state.copyWith(activePresetId: event.presetId));
    } catch (e) {
      emit(state.copyWith(
          status: PresetStatus.error,
          errorMessage: 'Failed to apply preset ${event.presetId}: $e'));
    }
  }
}
