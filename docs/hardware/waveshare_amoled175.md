# Board: Waveshare ESP32-S3-Touch-AMOLED-1.75

Primary target board for Animon firmware.

## Hardware summary

- SoC: ESP32-S3 (Xtensa LX7 dual core, Wi-Fi/BT, no PSRAM on this variant's
  default module — verify against the exact SKU before sizing buffers).
- Display: 1.75" AMOLED, SPI/QSPI interface (driver IC per Waveshare schematic;
  typically SH8601-class RGB/MIPI-DSI variant — confirm at implementation time).
- Touch: capacitive touch panel over I2C.
- IMU: onboard 6-axis (implementation TBD from schematic).
- Power/battery management with charger IC.

## Software integration

- HAL interfaces: `firmware/animon/main/src/hal/include/hal/hal_*.h`.
- Board implementation directory:
  `firmware/animon/main/src/hal/include/hal/boards/waveshare_amoled175/`
  (implementations land here; selected via Kconfig/sdkconfig).
- Build target: `esp32s3` in `sdkconfig.defaults`.

## Notes

TODO: fill in pin map, driver IC part numbers, initialization sequence and
known errata once the schematic review is done.