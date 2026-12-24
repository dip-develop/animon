// SPDX-License-Identifier: Apache-2.0

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum ManifestStatus { initial, loading, ready, saving, error }

@immutable
class ManifestState {
  const ManifestState({
    this.status = ManifestStatus.initial,
    this.manifestPath,
    this.lastSavedAt,
  });

  final ManifestStatus status;
  final String? manifestPath;
  final DateTime? lastSavedAt;

  ManifestState copyWith(
      {ManifestStatus? status, String? manifestPath, DateTime? lastSavedAt}) {
    return ManifestState(
      status: status ?? this.status,
      manifestPath: manifestPath ?? this.manifestPath,
      lastSavedAt: lastSavedAt ?? this.lastSavedAt,
    );
  }
}

sealed class ManifestEvent {
  const ManifestEvent();
}

class LoadManifestRequested extends ManifestEvent {
  const LoadManifestRequested(this.path);

  final String path;
}

class EditWeightChanged extends ManifestEvent {
  const EditWeightChanged({required this.inputName, required this.value});

  final String inputName;
  final double value;
}

class SaveManifestRequested extends ManifestEvent {}

/// TODO: wire LoadManifest/SavePreset use cases and persist edited weights.
class ManifestBloc extends Bloc<ManifestEvent, ManifestState> {
  ManifestBloc() : super(const ManifestState()) {
    on<LoadManifestRequested>((event, emit) async {
      emit(state.copyWith(status: ManifestStatus.loading));
      // TODO: load the manifest via LoadManifest use case + ManifestIo.
      await Future<void>.delayed(Duration.zero);
      emit(state.copyWith(
          status: ManifestStatus.ready, manifestPath: event.path));
    });
    on<EditWeightChanged>((event, emit) {
      // TODO: apply the weight edit to the loaded manifest state.
    });
    on<SaveManifestRequested>((event, emit) async {
      emit(state.copyWith(status: ManifestStatus.saving));
      // TODO: write via SavePreset/ManifestIo, then flip back to ready.
      await Future<void>.delayed(Duration.zero);
      emit(state.copyWith(
          status: ManifestStatus.ready, lastSavedAt: DateTime.now()));
    });
  }
}
