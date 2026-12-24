# Hardware migration notes

Goal: moving Animon to a new board (e.g. ESP32-S31) must touch only the HAL
board directory and build configuration — never services, tasks or UI code.

## Checklist for a new board

1. Create `firmware/animon/main/src/hal/boards/<new_board>/` with
   implementations of every interface in `hal/include/hal/hal_*.h`.
2. Add a board option to the `ANIMON_BOARD` choice in
   `firmware/animon/main/Kconfig.projbuild` and wire its source directory in
   `main/CMakeLists.txt`; keep `esp32s3` as the default target until migration
   is proven.
3. Verify peripheral differences: display controller commands, touch protocol,
   IMU register map, RTC source, audio path.
4. Re-run golden vectors on-device once C simulation exists (numerics must not
   change with board; only IO timing may).
5. Update `docs/hardware/` with the new board sheet and diff notes.

## Isolation rules

- No `#include` of board-specific headers outside `hal/boards/`.
- Board code never calls into services directly; it only implements HAL
  interfaces.
- Timing-sensitive behavior (timestep scheduling) stays in `task_simulation`,
  not in board drivers.