// SPDX-License-Identifier: Apache-2.0

/// HAL: touch input abstraction (board implementations in hal/boards/<board>/).
///
/// Reports raw touches and simple gestures; higher-level interpretation stays
/// in task_sensors, which publishes EV_TOUCH/EV_BUTTON on the event bus.

#ifndef HAL_HAL_TOUCH_H_
#define HAL_HAL_TOUCH_H_

#include <stdbool.h>
#include <stdint.h>

#include "esp_err.h"

#ifdef __cplusplus
extern "C" {
#endif

/// Gesture classes reported by `read_gesture`.
typedef enum {
    HAL_GESTURE_NONE = 0,
    HAL_GESTURE_TAP,
    HAL_GESTURE_DOUBLE_TAP,
    HAL_GESTURE_LONG_PRESS,
    HAL_GESTURE_SWIPE_UP,
    HAL_GESTURE_SWIPE_DOWN,
    HAL_GESTURE_SWIPE_LEFT,
    HAL_GESTURE_SWIPE_RIGHT,
} hal_gesture_t;

/// One touch sample in panel pixel coordinates.
typedef struct {
    bool active;      ///< false when no finger is down (x/y then invalid).
    uint16_t x;
    uint16_t y;
    hal_gesture_t gesture;  ///< HAL_GESTURE_NONE for a plain contact point.
} hal_touch_sample_t;

/// Function table implemented by the selected board's touch driver.
typedef struct {
    /// Initializes the touch controller (I2C address, sensitivity defaults).
    esp_err_t (*init)(void);
    /// Non-blocking poll of the current touch state.
    esp_err_t (*read)(hal_touch_sample_t *sample);
} hal_touch_ops_t;

/// Returns the ops of the board selected via Kconfig. Never NULL once
/// `hal_init()` succeeded.
const hal_touch_ops_t *hal_touch_get_ops(void);

#ifdef __cplusplus
}
#endif

#endif  // HAL_HAL_TOUCH_H_