// SPDX-License-Identifier: Apache-2.0

/// HAL: IMU abstraction (board implementations in hal/boards/<board>/).
///
/// Raw-sample interface only: shake/tilt detection and normalization live in
/// task_sensors so the same driver works for any board with any IMU chip.

#ifndef HAL_HAL_IMU_H_
#define HAL_HAL_IMU_H_

#include <stdint.h>

#include "esp_err.h"

#ifdef __cplusplus
extern "C" {
#endif

/// One 6-axis sample in sensor units (g and dps); normalization to the
/// manifest input range is done by task_sensors, not here.
typedef struct {
    float accel_g[3];   ///< x, y, z acceleration in g.
    float gyro_dps[3];  ///< x, y, z angular rate in degrees per second.
} hal_imu_sample_t;

/// Function table implemented by the selected board's IMU driver.
typedef struct {
    /// Initializes the sensor over I2C and enables the accel/gyro chains.
    esp_err_t (*init)(void);
    /// Non-blocking read of the latest sample (FIFO or single conversion).
    esp_err_t (*read)(hal_imu_sample_t *sample);
} hal_imu_ops_t;

/// Returns the ops of the board selected via Kconfig. Never NULL once
/// `hal_init()` succeeded.
const hal_imu_ops_t *hal_imu_get_ops(void);

#ifdef __cplusplus
}
#endif

#endif  // HAL_HAL_IMU_H_