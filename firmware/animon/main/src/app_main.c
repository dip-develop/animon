// SPDX-License-Identifier: Apache-2.0

/// Application entry point: boot wiring only, no business logic.
///
/// Order matters: NVS first (pet state + artifact metadata live there), then
/// the event bus, then the HAL board drivers, then the three tasks. See
/// firmware/animon/README.md for the architecture overview.

#include "esp_log.h"
#include "hal/hal.h"
#include "services/event_bus/event_bus.h"
#include "tasks/task_simulation.h"
#include "tasks/task_sensors.h"
#include "tasks/task_ui.h"

static const char *TAG = "animon";

void app_main(void) {
    ESP_LOGI(TAG, "Animon firmware scaffold booting");

    // TODO: nvs_flash_init() with the standard retry-and-erase fallback so a
    // corrupted partition recovers instead of bricking boot; afterwards load
    // the persisted pet state (pet_state_deserialize) and verify the model
    // artifact meta.json manifest hash.
    // TODO: Wi-Fi/BT provisioning path for RTC sync (hal_rtc set_time).

    esp_err_t err = event_bus_init();
    if (err != ESP_OK) {
        ESP_LOGE(TAG, "event bus init failed: %s", esp_err_to_name(err));
        return;
    }

    // Board drivers are selected at build time by the ANIMON_BOARD Kconfig
    // choice; hal_init() dispatches to whichever board directory was compiled.
    err = hal_init();
    if (err != ESP_OK) {
        ESP_LOGW(TAG, "HAL reported errors, continuing with degraded IO");
    }

    task_ui_start();
    task_simulation_start();
    task_sensors_start();

    ESP_LOGI(TAG, "scaffold boot complete");
}