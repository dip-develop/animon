# Animon Studio

Flutter visual configurator for Animon instances: edit manifest weights and
simulation coefficients, preview simulation curves, and export datasets for
training.

## Architecture

Layered, following the repo-wide decision in [ARCHITECTURE.md](../../ARCHITECTURE.md):

```
lib/
├── app.dart / main.dart        # MultiBlocProvider wiring + dark theme shell
└── src/
    ├── presentation/           # UI only: screens, blocs, reusable widgets
    │   ├── blocs/              # ManifestBloc, SimulationBloc, PresetBloc
    │   ├── screens/            # manifest editor, curves viewer, export
    │   └── widgets/            # weight_slider, status_banner
    ├── domain/                 # use-case stubs (load_manifest, run_simulation_preview,
    │                           # export_dataset, save_preset)
    ├── simulation/             # SimulationPreviewService — the Studio↔animon_core bridge
    └── data/                   # preset_repository (assets), manifest_io (disk YAML)
```

- **Presentation** never imports `animon_core` directly; it talks to blocs,
  which delegate to **domain** use cases and the **simulation** service.
- All state is immutable (events in → states out) via `flutter_bloc`.
- The manifest contract is defined by `packages/animon_core` and validated
  against `schemas/manifest.schema.json`; see [docs/manifest_spec.md](../../docs/manifest_spec.md).

Everything under `src/` is currently a typed scaffold: handlers emit
loading→ready transitions so the UI is navigable, but no business logic runs yet.

## Run

From the repo root (Dart workspace):

```sh
flutter pub get   # resolves apps/studio within the workspace
cd apps/studio
flutter run       # any desktop/mobile target
```

Tests: `flutter test` inside `apps/studio`.