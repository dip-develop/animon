// SPDX-License-Identifier: Apache-2.0

/// Board-independent HAL dispatcher (see hal/include/hal/hal.h).
#include <stddef.h>

#include "esp_err.h"
#include "esp_log.h"
#include "hal/hal.h"

static const char *TAG = "hal";

esp_err_t hal_init(void) {
    esp_err_t first_error = ESP_OK;
    // TODO: keep going after a failure so one dead peripheral does not hide
    // the others in the boot log; report each interface's result.
    const struct {
        const char *name;
        esp_err_t (*init)(void);
    } interfaces[] = {
        {"display", hal_display_get_ops()->init},
        {"touch", hal_touch_get_ops()->init},
        {"imu", hal_imu_get_ops()->init},
        {"audio", hal_audio_get_ops()->init},
        {"rtc", hal_rtc_get_ops()->init},
    };
    for (size_t i = 0; i < sizeof(interfaces) / sizeof(interfaces[0]); i++) {
        esp_err_t err = interfaces[i].init();
        if (err != ESP_OK) {
            ESP_LOGE(TAG, "%s init failed: %s", interfaces[i].name, esp_err_to_name(err));
            if (first_error == ESP_OK) {
                first_error = err;
            }
        }
    }
    return first_error;
}