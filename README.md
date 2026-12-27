# Animon

<p align="center">
  <img src="docs/brand/logo.jpeg" alt="animon logo" width="160">
</p>

**Animon** is an open-source "living" AI tamagotchi: every instance grows a unique
character driven by a small neural network, a deterministic simulation core, and
offline learning from interaction. It runs on the
[Waveshare ESP32-S3-Touch-AMOLED-1.75](firmware/animon/main/src/hal/boards/waveshare_amoled175/README.md)
with a Flutter companion studio for training and tuning.

Licensed under [Apache-2.0](LICENSE). Copyright 2026 Animon Contributors.

## Repository map

| Path | What it is |
|---|---|
| `packages/animon_core` | Pure Dart simulation/model/manifest core (no Flutter) |
| `packages/animon_tools` | Dart CLIs: manifest validation, dataset lint, golden tests |
| `apps/studio` | Flutter studio app (BLoC/Cubit) for managing instances and training |
| `training/` | Python training pipeline (dataset → INT8 model artifact) |
| `firmware/animon/` | ESP-IDF firmware with a board-independent HAL layer |
| `schemas/` | JSON Schema for manifests and datasets |
| `examples/` | Canonical manifest, sample dataset, golden test vectors |
| `docs/` | Manifest spec, dataset format, model contract, hardware notes |

## Data contract flow

```
manifest YAML → dataset (JSONL) → training (Python) → INT8 model → firmware (TFLM/ESP-DL)
```

See [ARCHITECTURE.md](ARCHITECTURE.md) for the full picture.

## Quick start

```sh
# Core + tools (Dart SDK >= 3.6)
dart pub get                      # resolves the whole workspace
dart test packages/animon_core packages/animon_tools
dart run animon_tools:manifest_validate examples/manifests/basic.yaml

# Studio app
cd apps/studio && flutter pub get && flutter run

# Training pipeline
cd training && pip install -e .[dev] && pytest
```

Firmware requires [ESP-IDF](https://docs.espressif.com/projects/esp-idf/) (v5.x)
with target `esp32s3`; see `firmware/animon/`.

## Brand

The visual identity is a circular badge on a deep dark base (`#0D131F`) with a
cyan-to-orchid neon gradient and a warm coral accent — built for dark themes and
GitHub. Tone: clear, technically sound, lively and approachable. See the
[brand book](docs/brand/brand-book.md) for palette, typography and usage rules.

## Contributing

Read [CONTRIBUTING.md](CONTRIBUTING.md) and the
[Code of Conduct](CODE_OF_CONDUCT.md).