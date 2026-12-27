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
  manifest hash does not match the active manifest. The flatbuffer wrapper is not
  built yet — see [INT8 export artifact](#int8-export-artifact-numpy-native) for
  what `training/` emits today.

## INT8 export artifact (numpy-native)

`training/` emits the artifact as a directory with two files
(`animon-export --manifest --dataset --checkpoint --output [--config] [--verify]`).

### Layout

`model.npz`, keys sorted for determinism:

- `W<i>_q` (int8 weight codes) and `W<i>_s` (float64 per-output-channel scales)
  for every hidden layer, plus `Wa_q`/`Wa_s` and `Ws_q`/`Ws_s` for the action and
  scalar heads.
- `b<i>`, `ba`, `bs`: float64 biases.
- `spec_<name>_scale` (float64) and `spec_<name>_zero_point` (int64) for each
  calibrated tensor boundary, `<name>` in `input`, `hidden_0..n`, `head_action`,
  `head_scalar`.

`meta.json` (sorted keys, no timestamps):

| field | value |
| --- | --- |
| `schema_version` | manifest `schema_version` |
| `manifest_hash` | sha256 of the manifest file |
| `dataset_hash` | sha256 of the training dataset file |
| `input_size` | 17 |
| `output_size` | 9 |
| `quantization` | `int8` |
| `target_runtime` | `tflm` (or `espdl`, per the manifest) |
| `weight_scheme` | `per_channel_symmetric_int8` |
| `activation_scheme` | `per_tensor_asymmetric_uint8` |
| `calibration_method` | `min_max` (or `percentile`) |
| `n_calibration_rows` | rows observed during calibration |

### Quantization schemes

- **Weights**: per-output-channel symmetric int8 — `scale[c] = max(|W[:, c]|) / 127`,
  zero-point 0. All-zero channels fall back to scale 1.0.
- **Activations**: per-tensor asymmetric uint8 over the observed range —
  `scale = (hi - lo) / 255`, `zero_point = clamp(round(-lo / scale), 0, 255)`;
  values outside the calibrated range clamp to the nearest code.
- **Biases** stay float64 and are added after the dequantized matmul.

### Calibration

Activation ranges come from a forward pass over the dataset's **training split**,
using the export CLI's fixed split seed, so the same dataset always calibrates on
the same rows. `min_max` is the default method (`percentile` clips both tails);
at least **64 rows** are required — fewer raises instead of producing degenerate
scales.

### Determinism

All quantization math runs in float64 with no RNG. `np.savez` writes fixed-timestamp
zip entries in argument order and `meta.json` is deterministic JSON, so identical
inputs produce byte-identical artifacts, and reloading an artifact reproduces the
same weight codes and predictions bit-for-bit.

### Fidelity gate

`animon-export --verify` compares the float64 model against the QDQ simulation on
the dataset's **validation** split (rows calibration never saw) and exits `3` when
a tolerance is missed:

- max absolute probability deviation over all 9 outputs ≤ **0.05**;
- action-head argmax agreement ≥ **0.95**.

On the seeded 512×17 test fixture healthy exports measure ≤ 0.040 deviation
(≤ 0.014 once trained) and 0.96–1.00 argmax agreement, while corrupted weight
codes land at 0.53–0.79 deviation or 0.50 agreement — the bounds pass real INT8
PTQ with headroom and reject gross breakage.

### Deferred packaging

The `.tflite` flatbuffer wrapper around this artifact is deferred to a follow-up
paired with issue #15's firmware loader choice; ESP-DL conversion is tracked in
issue #26. Until then the numpy-native directory above is the shipped artifact and
the firmware-side loader must read it directly.

## Versioning

The contract (17-in / 9-out, head layout) is part of `schema_version` major.
Changing input/output count or order requires a manifest schema major bump and
new golden vectors.