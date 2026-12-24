// SPDX-License-Identifier: Apache-2.0

/// Waveshare ESP32-S3-Touch-AMOLED-1.75 touch driver (stub).
///
/// Capacitive touch over I2C; reports panel-pixel contacts and simple
/// gestures. Only hal/include headers may be used here.

#include <stddef.h>

#include "hal/hal_touch.h"

static esp_err_t ws_touch_init(void) {
    // TODO: initialize the I2C bus, probe the capsense controller at its
    // board address and load default sensitivity/tuning parameters.
    return ESP_OK;
}

static esp_err_t ws_touch_read(hal_touch_sample_t *sample) {
    if (sample == NULL) {
        return ESP_ERR_INVALID_ARG;
    }
    sample->active = false;
    sample->x = 0;
    sample->y = 0;
    sample->gesture = HAL_GESTURE_NONE;
    // TODO: read contact coordinates from the controller, map them to the
    // 466x466 panel space and run simple tap/swipe/long-press recognition.
    return ESP_OK;
}

static const hal_touch_ops_t s_ws_touch_ops = {
    .init = ws_touch_init,
    .read = ws_touch_read,
};

const hal_touch_ops_t *hal_touch_get_ops(void) {
    return &s_ws_touch_ops;
}