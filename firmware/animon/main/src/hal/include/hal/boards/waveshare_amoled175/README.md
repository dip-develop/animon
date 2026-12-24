# Board: waveshare_amoled175

Board-specific implementations of the HAL interfaces in `hal/include/hal/`
for the Waveshare ESP32-S3-Touch-AMOLED-1.75.

Implementations land here (selected via Kconfig/sdkconfig at build time):

- `hal_display_impl.c` — AMOLED driver (controller per schematic, TBD).
- `hal_touch_impl.c` — capacitive touch over I2C.
- `hal_imu_impl.c` — onboard IMU driver.
- `hal_audio_impl.c` — buzzer/audio path.
- `hal_rtc_impl.c` — RTC source for offline catch-up.

Rules: nothing outside this directory may include board-specific headers, and
board code never calls services directly (see `docs/hardware/migration_notes.md`).