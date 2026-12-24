# Animon firmware

ESP-IDF application for the Animon living tamagotchi. Current target board:
Waveshare ESP32-S3-Touch-AMOLED-1.75 (466x466 QSPI AMOLED, capacitive touch,
IMU, mic + speaker amp, RTC). Hardware access is isolated behind a HAL so the
board can be migrated without touching application code.

## Architecture

Three FreeRTOS tasks communicate exclusively through an event bus; all
hardware access goes through board-independent HAL interfaces.

```
app_main (boot wiring)
  ├─ task_ui          (high)   render AMOLED, react to state/action events
  ├─ task_simulation  (medium) advance pet state, run INT8 model inference
  └─ task_sensors     (low)    poll IMU/touch/audio/buttons, publish events
            │
            ▼
      event bus (services/event_bus/)  — pub/sub via FreeRTOS queues
            │
            ▼
      HAL interfaces (hal/include/hal/)  — display, touch, imu, audio, rtc
            │
            ▼
      board drivers (hal/boards/<board>/)  — selected by ANIMON_BOARD Kconfig
```

- **Event bus** (`main/src/services/event_bus/`): fixed-size typed events
  (`events.h`) broadcast through per-subscriber FreeRTOS queues. Tasks never
  call each other directly.
- **Simulation** (`main/src/services/simulation/`): C mirror of `animon_core`
  numerics — the 17-input / 9-output model contract from
  `examples/manifests/basic.yaml`, verified against golden vectors in
  `examples/test_vectors/` (protocol in [`ARCHITECTURE.md`](../../ARCHITECTURE.md)).
  `pet_state_step` reproduces the Dart simulator bit-for-bit using `double`
  state (host tests replay the flat `seed_*.txt` vector exports via
  `test/host/run_tests.sh`, plain gcc, no ESP-IDF); coefficients live in
  `sim_config_t` (`sim_config_from_basic_manifest`, hand-mirrored from
  basic.yaml v1.0.0 until manifest codegen lands).
- **AI** (`main/src/services/ai/`): INT8-quantized TFLM backend (ESP-DL
  planned), artifact contract in `main/src/services/ai/model_data/README.md`
  and [`docs/model_contract.md`](../../docs/model_contract.md).
- **HAL isolation**: services and tasks include only `hal/hal.h` /
  `hal/hal_*.h`. Board code lives exclusively under
  `main/src/hal/boards/<board>/` and is selected at build time by the
  `ANIMON_BOARD` Kconfig choice (`main/Kconfig.projbuild`). Migration rules:
  [`docs/hardware/migration_notes.md`](../../docs/hardware/migration_notes.md).

## Build (placeholder)

Requires ESP-IDF v5.x with the `esp32s3` target.

```sh
cd firmware/animon
idf.py set-target esp32s3
idf.py menuconfig   # optional: "Animon board selection" -> ANIMON_BOARD
idf.py build flash monitor
```

Defaults live in `sdkconfig.defaults` (flash size, custom partition table from
`partitions.csv`, 1 kHz FreeRTOS tick). Full CI/build instructions land with
the first real feature commit.

## Status

Scaffold only: every module is a stub with TODO markers describing its
intended behavior. No business logic yet — see the individual `TODO:` comments
in `main/src/` and the host test protocol in `test/host/`.