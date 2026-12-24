// SPDX-License-Identifier: Apache-2.0

/// HAL: real-time clock abstraction (board implementations in hal/boards/<board>/).
///
/// The RTC is the source for offline catch-up (manifest
/// simulation.offline_catchup.source: rtc): on boot task_simulation reads the
/// wall clock to compute how much pet time elapsed while the device slept.

#ifndef HAL_HAL_RTC_H_
#define HAL_HAL_RTC_H_

#include <stdint.h>

#include "esp_err.h"

#ifdef __cplusplus
extern "C" {
#endif

/// Calendar time in UTC.
typedef struct {
    uint16_t year;   ///< Full year, e.g. 2026.
    uint8_t month;   ///< 1..12.
    uint8_t day;     ///< 1..31.
    uint8_t hour;    ///< 0..23.
    uint8_t minute;  ///< 0..59.
    uint8_t second;  ///< 0..60 (leap second tolerated).
} hal_rtc_time_t;

/// Function table implemented by the selected board's RTC driver.
typedef struct {
    /// Initializes the RTC peripheral (or external chip over I2C).
    esp_err_t (*init)(void);
    /// Reads the current UTC time.
    esp_err_t (*get_time)(hal_rtc_time_t *time);
    /// Sets the UTC time (from studio sync or NTP when WLAN is available).
    esp_err_t (*set_time)(const hal_rtc_time_t *time);
} hal_rtc_ops_t;

/// Returns the ops of the board selected via Kconfig. Never NULL once
/// `hal_init()` succeeded.
const hal_rtc_ops_t *hal_rtc_get_ops(void);

#ifdef __cplusplus
}
#endif

#endif  // HAL_HAL_RTC_H_