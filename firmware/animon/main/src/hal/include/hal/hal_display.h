// SPDX-License-Identifier: Apache-2.0

/// HAL: display abstraction (board implementations in hal/boards/<board>/).
///
/// Services and tasks only ever see `hal_display_ops_t`; the concrete driver
/// (QSPI AMOLED on the current board, anything else after migration) is bound
/// at build time via the ANIMON_BOARD Kconfig choice.

#ifndef HAL_HAL_DISPLAY_H_
#define HAL_HAL_DISPLAY_H_

#include <stdbool.h>
#include <stdint.h>

#include "esp_err.h"

#ifdef __cplusplus
extern "C" {
#endif

/// RGB565 pixel format used by every board display for now.
typedef uint16_t hal_color_t;

/// Function table implemented by the selected board's display driver.
typedef struct {
    /// Initializes the panel (QSPI link, controller, backlight). Idempotent.
    esp_err_t (*init)(void);
    /// Reports the native panel resolution.
    esp_err_t (*get_size)(uint16_t *width, uint16_t *height);
    /// Copies a `w`x`h` block of RGB565 pixels to (x, y). Must not block
    /// indefinitely; DMA transfers are preferred.
    esp_err_t (*blit)(uint16_t x, uint16_t y, uint16_t w, uint16_t h,
                      const hal_color_t *pixels);
    /// Fills the whole panel with one color (boot splash / clear).
    esp_err_t (*fill)(hal_color_t color);
    /// Puts the panel to sleep / wakes it (battery saving).
    esp_err_t (*set_power)(bool on);
} hal_display_ops_t;

/// Returns the ops of the board selected via Kconfig. Never NULL once
/// `hal_init()` succeeded.
const hal_display_ops_t *hal_display_get_ops(void);

#ifdef __cplusplus
}
#endif

#endif  // HAL_HAL_DISPLAY_H_