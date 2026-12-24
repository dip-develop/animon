# SPDX-License-Identifier: Apache-2.0
idf_component_register(
    SRCS
        "src/app_main.c"
        "src/tasks/task_ui.c"
        "src/tasks/task_simulation.c"
        "src/tasks/task_sensors.c"
        "src/services/simulation/pet_state.c"
    INCLUDE_DIRS
        "src"
        "src/hal/include"
)