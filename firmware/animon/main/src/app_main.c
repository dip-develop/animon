// SPDX-License-Identifier: Apache-2.0

#include "esp_log.h"

static const char *TAG = "animon";

/// Application entry point.
///
/// TODO: initialise NVS, event bus, HAL board driver and spawn the three
/// FreeRTOS tasks (task_ui, task_simulation, task_sensors).
void app_main(void) {
    ESP_LOGI(TAG, "Animon firmware skeleton booting");
}