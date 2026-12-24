// SPDX-License-Identifier: Apache-2.0

/// Waveshare ESP32-S3-Touch-AMOLED-1.75 RTC driver (stub).
///
/// Backs offline catch-up (manifest simulation.offline_catchup.source: rtc):
/// task_simulation reads the wall clock at boot to compute elapsed pet time.
/// Only hal/include headers may be used here.

#include <stddef.h>

#include "hal/hal_rtc.h"

static esp_err_t ws_rtc_init(void) {
    // TODO: initialize the RTC source (internal RTC controller or external
    // chip over I2C, per board schematic) and verify it is running.
    return ESP_OK;
}

static esp_err_t ws_rtc_get_time(hal_rtc_time_t *time) {
    if (time == NULL) {
        return ESP_ERR_INVALID_ARG;
    }
    time->year = 2026;
    time->month = 1;
    time->day = 1;
    time->hour = 0;
    time->minute = 0;
    time->second = 0;
    // TODO: read the calendar registers and convert to UTC.
    return ESP_OK;
}

static esp_err_t ws_rtc_set_time(const hal_rtc_time_t *time) {
    if (time == NULL) {
        return ESP_ERR_INVALID_ARG;
    }
    // TODO: write the calendar registers (studio sync or NTP over WLAN).
    return ESP_OK;
}

static const hal_rtc_ops_t s_ws_rtc_ops = {
    .init = ws_rtc_init,
    .get_time = ws_rtc_get_time,
    .set_time = ws_rtc_set_time,
};

const hal_rtc_ops_t *hal_rtc_get_ops(void) {
    return &s_ws_rtc_ops;
}