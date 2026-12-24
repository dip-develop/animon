# Contributing to Animon

Thanks for your interest! This project is Apache-2.0 licensed; by contributing
you agree that your contributions are licensed under the same terms.

## Ground rules

- Read and follow the [Code of Conduct](CODE_OF_CONDUCT.md).
- One concern per pull request; keep diffs small and reviewable.
- All code, comments, docs and commit messages in English.
- New source files carry an SPDX header:
  `// SPDX-License-Identifier: Apache-2.0` (or `#` for Python/YAML-adjacent tooling).

## Development setup

1. Install a Dart SDK >= 3.6 and Flutter (stable).
2. `dart pub get` at the repo root resolves the whole workspace.
3. For firmware: ESP-IDF v5.x with the `esp32s3` target.
4. For training: Python >= 3.10, `pip install -e training[dev]`.

## Before opening a PR

- `dart analyze` and `dart format --set-exit-if-changed` on changed Dart files.
- `dart test` for the affected package.
- Manifest changes must keep `examples/manifests/basic.yaml` valid:
  `dart run animon_tools:manifest_validate examples/manifests/basic.yaml`.
- Simulation changes that alter numeric behavior require regenerated golden
  vectors (`examples/test_vectors/`) — see the Dart↔C sync protocol in
  [ARCHITECTURE.md](ARCHITECTURE.md).

## Commit style

Conventional commits: `feat:`, `fix:`, `chore:`, `docs:`, `refactor:`, `test:`.