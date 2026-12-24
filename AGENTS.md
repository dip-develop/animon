# AGENTS.md

Polyglot monorepo: Dart pub workspace + Python training + ESP-IDF firmware. Data flow: manifest YAML → dataset (JSONL) → training → INT8 model → firmware (TFLM/ESP-DL). Prose docs: `README.md`, `ARCHITECTURE.md`, `CONTRIBUTING.md`; this file lists what is easy to miss.

## Layout

- `packages/animon_core` — pure Dart library (only dep: `yaml`). **Must stay Flutter-free** so simulation math can be mirrored 1:1 in C firmware.
- `packages/animon_tools` — Dart CLIs (`manifest_validate`, `dataset_lint`, `golden_test`, `manifest_diff`); path-depends on animon_core.
- `apps/studio` — Flutter app (flutter_bloc). Entry `lib/main.dart` → `StudioApp` in `lib/app.dart`.
- `training/` — Python package; skeleton only (`src/animon_training/{data,models,export}`).
- `firmware/animon/` — ESP-IDF / ESP32-S3 app; scaffold only, all stubs with TODOs.
- `examples/manifests/basic.yaml` — canonical manifest; `examples/test_vectors/seed_*.yaml` — golden vectors (see below).

Root `pubspec.yaml` is a Dart pub workspace (`packages/animon_core`, `packages/animon_tools`, `apps/studio`). **Flutter SDK is required even for pure-Dart work** because the workspace includes studio; if plain `dart pub get` misbehaves at root, use `flutter pub get`.

## Commands

Dart:
- `dart analyze` + `dart test` in `packages/animon_core` and `packages/animon_tools`; `flutter analyze` + `flutter test` in `apps/studio`. Single file: `dart test test/foo_test.dart`. No services or network needed.
- After any manifest or schema change: `dart run animon_tools:manifest_validate examples/manifests/basic.yaml` must pass.
- Format changed Dart files with `dart format --set-exit-if-changed <files>` (required by CONTRIBUTING.md, not enforced in CI).

Python (from `training/`): `pip install -e ".[dev]"` then `pytest`.

Firmware host tests (plain gcc, no ESP-IDF): `./firmware/animon/test/host/run_tests.sh`. It compiles the simulation C against a stub `esp_err.h` and replays golden vectors; **keep `-ffp-contract=off`** so C doubles stay bit-identical to Dart.

On hardware (ESP-IDF v5.x): `idf.py set-target esp32s3` → `idf.py menuconfig` (pick `ANIMON_BOARD`) → `idf.py build flash monitor`.

CI (push to main + PRs) runs exactly the above per component: core/tools analyze+test then manifest_validate, studio flutter analyze+test, training pytest, firmware host tests.

## Golden vectors — cross-language sync protocol

Dart `animon_core` is the source of truth for simulation math; firmware replays it:
1. Regenerate vectors with the `golden_test` CLI into `examples/test_vectors/seed_*.yaml` (flat `.txt` exports via `golden_test --export`).
2. Any change to Dart simulation → regenerate and commit vectors in the same change.
3. Firmware host tests fail on mismatch beyond the agreed epsilon.
4. **Append-only per seed: never edit vector history; add a new seed file.**

Firmware sim coefficients are hand-mirrored from `basic.yaml` v1.0.0 until manifest codegen lands — update them manually if you change the manifest.

## Conventions (from CONTRIBUTING.md)

- English only: code, comments, docs, commit messages.
- SPDX header on every new source file: `// SPDX-License-Identifier: Apache-2.0` (`#` for Python/YAML tooling).
- Conventional commits (`feat:`, `fix:`, `chore:`, `docs:`, `refactor:`, `test:`); small diffs, one concern per PR.

## Firmware layering

- Entry: `firmware/animon/main/src/app_main.c`; FreeRTOS tasks `task_ui` / `task_simulation` / `task_sensors` communicate via `services/event_bus/`.
- Services/tasks may only include `hal/hal*.h`, never board code. Board impls: `main/src/hal/boards/waveshare_amoled175/`, selected by the `ANIMON_BOARD` Kconfig (`main/Kconfig.projbuild`).

## Gotchas

- Root `.gitignore` ignores `pubspec.lock` but keeps `packages/*/pubspec.lock`; a root lockfile is committed anyway.
- No codegen yet; no import aliases beyond standard package imports.