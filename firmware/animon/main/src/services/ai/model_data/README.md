# Model data: INT8 artifact contract

This directory holds (or will hold, via the build/export pipeline) the
quantized model artifact consumed by `services/ai/tflm_runner.c`.

## Files

- `model.tflite` — INT8-quantized flatbuffer of the MLP
  (`17 -> [32, 32] -> softmax(7) + sigmoid(2)`, see docs/model_contract.md).
  Produced by `training/` export; never hand-edited.
- `meta.json` — metadata sidecar written by the same export step.

## meta.json contract

| Field | Meaning |
|---|---|
| `schema_version` | Manifest schema version the artifact was trained for. |
| `manifest_hash` | sha256 of the manifest (`examples/manifests/basic.yaml`). Firmware refuses to load an artifact whose hash does not match the active manifest. |
| `dataset_hash` | sha256 of the training dataset (JSONL), for reproducibility audits. |
| `input_size` / `output_size` | Must be 17 / 9; a mismatch is a hard error. |
| `quantization` | `"int8"` (per-channel where supported). |
| `target_runtime` | `"tflm"` or `"espdl"`, mirroring the manifest field. |

## Rules

- The artifact and sidecar are generated, append-only per training run; the
  firmware build embeds or ships them read-only.
- Changing input/output count or order requires a manifest schema major bump
  and new golden vectors (docs/model_contract.md "Versioning").