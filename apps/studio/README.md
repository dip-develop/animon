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
    ├── domain/                 # use cases: manifest_edits (wired); load_manifest,
    │                           # run_simulation_preview, export_dataset, save_preset (stubs)
    ├── simulation/             # SimulationPreviewService — the Studio↔animon_core bridge
    └── data/                   # preset_repository (assets), manifest_io (disk YAML)
```

- **Presentation** hosts the blocs, which own the `animon_core` contract
  (typed `Manifest`, `ValidationIssue`) and delegate IO to the **data** layer.
- All state is immutable (events in → states out) via `flutter_bloc`.
- The manifest contract is defined by `packages/animon_core` and validated
  against `schemas/manifest.schema.json`; see [docs/manifest_spec.md](../../docs/manifest_spec.md).

The manifest-editing slice is wired to `packages/animon_core`: blocs load,
validate, edit (decay coefficients) and save real manifests via
`ManifestIo`/`PresetRepository`. Curves preview, export and dataset tooling
remain TODO scaffolds.

## Run

From the repo root (Dart workspace):

```sh
flutter pub get   # resolves apps/studio within the workspace
cd apps/studio
flutter run       # any desktop/mobile target
```

Tests: `flutter test` inside `apps/studio`.