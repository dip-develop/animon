# Board: waveshare_amoled175

Board-specific implementations of the HAL interfaces in `hal/include/hal/`
for the Waveshare ESP32-S3-Touch-AMOLED-1.75 (466x466 QSPI AMOLED, capsense
touch, 6-axis IMU, mic + speaker amp, RTC).

Selected at build time by the `ANIMON_BOARD` Kconfig choice
(`main/Kconfig.projbuild`); exactly one board directory is compiled in.

- `hal_display_impl.c` — AMOLED driver (QSPI init, blit/fill/power; controller
  per schematic, TBD).
- `hal_touch_impl.c` — capacitive touch over I2C (contacts + gestures).
- `hal_imu_impl.c` — onboard IMU driver (raw accel/gyro samples).
- `hal_audio_impl.c` — speaker amp / mic path (tones, PCM, wake-word poll).
- `hal_rtc_impl.c` — RTC source for offline catch-up.

Rules: nothing outside this directory may include board-specific headers, and
board code never calls services directly (see `docs/hardware/migration_notes.md`).