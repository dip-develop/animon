// SPDX-License-Identifier: Apache-2.0

import 'package:animon_core/animon_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/manifest_io.dart';
import '../../domain/manifest_edits.dart';

enum ManifestStatus { initial, loading, ready, saving, error }

@immutable
class ManifestState {
  const ManifestState({
    this.status = ManifestStatus.initial,
    this.manifestPath,
    this.lastSavedAt,
    this.manifest,
    this.issues = const [],
    this.errorMessage,
  });

  final ManifestStatus status;
  final String? manifestPath;
  final DateTime? lastSavedAt;

  /// Parsed manifest once [ManifestStatus.ready]; null before first load.
  final Manifest? manifest;

  /// Semantic validation issues from animon_core's `validateManifest`;
  /// non-empty issues do not block editing, they surface in the UI banner.
  final List<ValidationIssue> issues;
  final String? errorMessage;

  ManifestState copyWith({
    ManifestStatus? status,
    String? manifestPath,
    DateTime? lastSavedAt,
    Manifest? manifest,
    List<ValidationIssue>? issues,
    String? errorMessage,
  }) {
    return ManifestState(
      status: status ?? this.status,
      manifestPath: manifestPath ?? this.manifestPath,
      lastSavedAt: lastSavedAt ?? this.lastSavedAt,
      manifest: manifest ?? this.manifest,
      issues: issues ?? this.issues,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

sealed class ManifestEvent {
  const ManifestEvent();
}

/// Loads a manifest. With [path] the YAML is read from disk; without it the
/// bundled `assets/presets/default_manifest.yaml` is loaded instead.
class LoadManifestRequested extends ManifestEvent {
  const LoadManifestRequested({this.path});

  final String? path;
}

/// Replaces the editor manifest with an externally produced one (e.g. a
/// preset applied through [ApplyPresetRequested] on PresetBloc).
class ApplyManifestRequested extends ManifestEvent {
  const ApplyManifestRequested(this.manifest);

  final Manifest manifest;
}

/// Sets one editable decay coefficient ([EditableCoefficient.id]) to [value].
class EditWeightChanged extends ManifestEvent {
  const EditWeightChanged({required this.coefficientId, required this.value});

  final String coefficientId;
  final double value;
}

/// Serializes the edited manifest back to YAML. [path] overrides the path the
/// manifest was loaded from; without either the save fails with an error.
class SaveManifestRequested extends ManifestEvent {
  const SaveManifestRequested({this.path});

  final String? path;
}

class ManifestBloc extends Bloc<ManifestEvent, ManifestState> {
  ManifestBloc({ManifestIo? io})
      : _io = io ?? const ManifestIo(),
        super(const ManifestState()) {
    on<LoadManifestRequested>(_load);
    on<ApplyManifestRequested>(_apply);
    on<EditWeightChanged>(_edit);
    on<SaveManifestRequested>(_save);
  }

  final ManifestIo _io;

  Future<void> _load(
      LoadManifestRequested event, Emitter<ManifestState> emit) async {
    emit(ManifestState(
        status: ManifestStatus.loading, manifestPath: event.path));
    try {
      final source = event.path != null
          ? await _io.read(event.path!)
          : await _io.loadAsset('default_manifest.yaml');
      if (source == null) {
        emit(ManifestState(
            status: ManifestStatus.error,
            manifestPath: event.path,
            errorMessage: 'Manifest not found: ${event.path}'));
        return;
      }
      final manifest = parseManifestYaml(source);
      emit(ManifestState(
        status: ManifestStatus.ready,
        manifestPath: event.path,
        manifest: manifest,
        issues: validateManifest(manifest).issues,
      ));
    } on ParseManifestException catch (e) {
      emit(ManifestState(
          status: ManifestStatus.error,
          manifestPath: event.path,
          errorMessage: e.message));
    }
  }

  void _apply(ApplyManifestRequested event, Emitter<ManifestState> emit) {
    emit(ManifestState(
      status: ManifestStatus.ready,
      manifestPath: state.manifestPath,
      lastSavedAt: state.lastSavedAt,
      manifest: event.manifest,
      issues: validateManifest(event.manifest).issues,
    ));
  }

  void _edit(EditWeightChanged event, Emitter<ManifestState> emit) {
    final current = state.manifest;
    if (current == null) return;
    final matches = kEditableCoefficients
        .where((c) => c.id == event.coefficientId)
        .toList();
    if (matches.isEmpty) {
      emit(state.copyWith(
          status: ManifestStatus.error,
          errorMessage: 'Unknown coefficient: ${event.coefficientId}'));
      return;
    }
    try {
      final updated =
          applyCoefficientEdit(current, matches.first.path, event.value);
      emit(ManifestState(
        status: ManifestStatus.ready,
        manifestPath: state.manifestPath,
        lastSavedAt: state.lastSavedAt,
        manifest: updated,
        issues: validateManifest(updated).issues,
      ));
    } on FormatException catch (e) {
      emit(state.copyWith(
          status: ManifestStatus.error, errorMessage: e.message));
    }
  }

  Future<void> _save(
      SaveManifestRequested event, Emitter<ManifestState> emit) async {
    final manifest = state.manifest;
    if (manifest == null) {
      emit(state.copyWith(
          status: ManifestStatus.error, errorMessage: 'No manifest loaded'));
      return;
    }
    final path = event.path ?? state.manifestPath;
    if (path == null) {
      emit(state.copyWith(
          status: ManifestStatus.error,
          errorMessage: 'No save path: load from disk or pass one'));
      return;
    }
    emit(state.copyWith(status: ManifestStatus.saving));
    try {
      await _io.write(path, manifest.toYaml());
      emit(ManifestState(
        status: ManifestStatus.ready,
        manifestPath: path,
        lastSavedAt: DateTime.now(),
        manifest: manifest,
        issues: state.issues,
      ));
    } catch (e) {
      emit(state.copyWith(
          status: ManifestStatus.error, errorMessage: 'Save failed: $e'));
    }
  }
}
