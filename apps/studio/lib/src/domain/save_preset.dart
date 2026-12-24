// SPDX-License-Identifier: Apache-2.0

/// Persists the current manifest as a named preset under `assets/presets/`.
abstract class SavePreset {
  /// TODO: copy the edited manifest into `assets/presets/<name>.yaml` and
  /// refresh the preset list shown in the studio.
  Future<void> call(String name);
}
