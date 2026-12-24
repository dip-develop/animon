# Model contract

## Tensor contract

- **Input**: 17 floats, normalized per the manifest `inputs` block, in index
  order 0–16.
- **Output head A**: softmax over 7 logits (indices 0–6): feed, play, sleep,
  clean, discipline_check, soothe, idle. Action selection picks argmax with
  urgency gating from head B.
- **Output head B**: 2 sigmoids (indices 7–8): urgency, mood_valence, range
  `[0, 1]`.

## Architecture

MLP: `17 → [32, 32] → heads`. Trained in Python (`training/`), exported as an
INT8-quantized artifact.

## Artifact

- Quantization: `int8` (per-channel where supported).
- Runtimes: **TFLM** (Micro) or **ESP-DL**, selected by manifest
  `model.quantization.target_runtime`.
- Packaging: flatbuffer + a metadata sidecar recording manifest hash, training
  dataset hash and schema_version. Firmware refuses to load an artifact whose
  manifest hash does not match the active manifest.

## Versioning

The contract (17-in / 9-out, head layout) is part of `schema_version` major.
Changing input/output count or order requires a manifest schema major bump and
new golden vectors.