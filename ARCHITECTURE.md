# Architecture

## Layers

```
┌─────────────────────────────────────────────────────────────┐
│ apps/studio (Flutter, BLoC/Cubit)                           │
│   presentation → domain → simulation/data                   │
├─────────────────────────────────────────────────────────────┤
│ packages/animon_core (pure Dart)                            │
│   model / simulation / dataset / manifest / util            │
├─────────────────────────────────────────────────────────────┤
│ training/ (Python)                                          │
│   data → models → export (INT8 artifact)                    │
├─────────────────────────────────────────────────────────────┤
│ firmware/animon (ESP-IDF, C)                                │
│   tasks → services → hal (board-independent interfaces)     │
└─────────────────────────────────────────────────────────────┘
```

`animon_core` has zero Flutter dependencies so it can run in CLI tools, tests
and (via golden vectors) be mirrored 1:1 in C on the device.

## Data contract flow

1. **Manifest** (`examples/manifests/basic.yaml`, canonical YAML): defines the
   genome, the 17 inputs / 9 outputs, simulation decay/evolution parameters and
   the model architecture. Validated against `schemas/manifest.schema.json`.
2. **Dataset** (JSONL): rows of normalized inputs + target outputs in index
   order (`schemas/dataset.schema.json`). Produced by the studio and by
   simulation rollouts.
3. **Training** (`training/`): consumes dataset + manifest, trains the MLP,
   quantizes to INT8.
4. **Model artifact**: TFLM / ESP-DL compatible flatbuffer, loaded by firmware.
5. **Firmware**: runs the same simulation equations as `animon_core` and feeds
   the model every timestep (60 s sim time).

## Firmware: 3 FreeRTOS tasks

| Task | Priority | Responsibility |
|---|---|---|
| `task_ui` | high | Render AMOLED, poll touch, animate |
| `task_simulation` | medium | Advance pet state, run model inference, publish events |
| `task_sensors` | low | Read IMU/RTC/etc., normalize into input vector |

Tasks communicate exclusively through the event bus
(`firmware/animon/main/src/services/event_bus/`).

## HAL isolation

All hardware access goes through abstract interfaces in
`main/src/hal/include/hal/` (`hal_display.h`, `hal_touch.h`, `hal_imu.h`,
`hal_audio.h`, `hal_rtc.h`). Board implementations live under
`hal/boards/<board>/` and are selected at build time. This keeps a future
migration (e.g. ESP32-S31) to a new board directory plus sdkconfig, with no
changes to services or tasks.

## Dart↔C golden-vector sync protocol

The simulation in C must stay numerically identical to `animon_core`.

1. `animon_core` produces golden vectors: a YAML file with a header (source
   commit, manifest hash), a list of `{inputs, expected_outputs}` steps and
   final state checksums (`examples/test_vectors/seed_0001.yaml`).
2. When simulation code changes in Dart, regenerate vectors
   (`animon_tools:golden_test`) and commit them with the change.
3. The firmware CI replays the vectors (`test/host/run_tests.sh` against the
   flat `seed_*.txt` exports, written by `golden_test --export`) and fails on
   any mismatch beyond the agreed epsilon.
4. Vectors are append-only per seed; never edit history, add a new file.