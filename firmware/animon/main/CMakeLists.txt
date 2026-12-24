# SPDX-License-Identifier: Apache-2.0

# Board selection (ANIMON_BOARD Kconfig choice) picks exactly one board source
# directory; services/tasks never see board-specific code.
set(ANIMON_BOARD_DIR "")
if(CONFIG_ANIMON_BOARD_WAVESHARE_AMOLED175)
    set(ANIMON_BOARD_DIR "src/hal/boards/waveshare_amoled175")
else()
    message(FATAL_ERROR
        "No ANIMON_BOARD selected. Enable one in menuconfig under "
        "'Animon board selection' (see main/Kconfig.projbuild).")
endif()

idf_component_register(
    SRCS
        "src/app_main.c"
        "src/hal/hal.c"
        "${ANIMON_BOARD_DIR}/hal_display_impl.c"
        "${ANIMON_BOARD_DIR}/hal_touch_impl.c"
        "${ANIMON_BOARD_DIR}/hal_imu_impl.c"
        "${ANIMON_BOARD_DIR}/hal_audio_impl.c"
        "${ANIMON_BOARD_DIR}/hal_rtc_impl.c"
        "src/services/event_bus/event_bus.c"
        "src/services/simulation/pet_state.c"
        "src/services/ai/tflm_runner.c"
        "src/tasks/task_ui.c"
        "src/tasks/task_simulation.c"
        "src/tasks/task_sensors.c"
    INCLUDE_DIRS
        "src"
        "src/hal/include"
)