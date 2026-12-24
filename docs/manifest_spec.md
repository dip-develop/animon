# Manifest specification

The manifest is the single source of truth describing one Animon instance
class: its genome, input/output contract, simulation parameters and model
architecture. Canonical format is **YAML**; `schemas/manifest.schema.json`
(JSON Schema draft 2020-12) describes the same structure.

## Top-level sections

- `schema_version`: semver of the manifest format (currently `1.0.0`).
- `genome`: fixed-at-birth genes. Each gene has an explicit index, range
  `[0.0, 1.0]`. Indices 0–5: species_id, temperament, stubbornness, empathy,
  metabolism, curiosity.
- `inputs`: exactly 17 entries, indices 0–16, grouped `genome` (0–5),
  `dynamic` (6–12) and `learned` (13–16). Each entry: name, group, index,
  type, range, normalization (`identity` | `linear` | `sinusoid`) with params.
- `outputs`: exactly 9 entries. Head 1: softmax over indices 0–6 (feed, play,
  sleep, clean, discipline_check, soothe, idle). Head 2: sigmoid over indices
  7–8 (urgency, mood_valence), range `[0, 1]`.
- `simulation`: timestep, lifespan, decay rates, evolution stages/archetypes,
  offline catch-up policy.
- `model`: architecture (`mlp`), input size, hidden layers, heads, quantization
  target (`tflm|espdl`).
- `dataset`: format, column order, minimum samples, train/val split.

See `examples/manifests/basic.yaml` for the canonical example and
`docs/model_contract.md` for the tensor contract.