// SPDX-License-Identifier: Apache-2.0

/// HAL aggregator: single include for board-independent hardware access.
///
/// Board selection happens at build time through the ANIMON_BOARD Kconfig
/// choice (see main/Kconfig.projbuild): exactly one directory under
/// `hal/boards/` is compiled in and provides the `hal_*_get_ops()` symbols.
/// Services, tasks and UI code must include only this header (or the specific
/// `hal/hal_*.h` interface) and never anything board-specific.

#ifndef HAL_HAL_H_
#define HAL_HAL_H_

#include "esp_err.h"
#include "hal/hal_audio.h"
#include "hal/hal_display.h"
#include "hal/hal_imu.h"
#include "hal/hal_rtc.h"
#include "hal/hal_touch.h"

#ifdef __cplusplus
extern "C" {
#endif

/// Initializes every HAL interface of the selected board (display, touch,
/// IMU, audio, RTC) in a fixed order. Call once from app_main after the event
/// bus is up. Returns the first error encountered; later interfaces are still
/// attempted so diagnostics see all failures.
esp_err_t hal_init(void);

#ifdef __cplusplus
}
#endif

#endif  // HAL_HAL_H_