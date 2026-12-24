// SPDX-License-Identifier: Apache-2.0

/// Waveshare ESP32-S3-Touch-AMOLED-1.75 IMU driver (stub).
///
/// Onboard 6-axis IMU over I2C (chip per board schematic, TBD). Raw samples
/// only; shake/tilt logic lives in task_sensors. Only hal/include headers may
/// be used here.

#include <stddef.h>

#include "hal/hal_imu.h"

static esp_err_t ws_imu_init(void) {
    // TODO: initialize I2C, reset the IMU, enable accel + gyro chains at the
    // sample rate chosen for shake detection and configure the FIFO if used.
    return ESP_OK;
}

static esp_err_t ws_imu_read(hal_imu_sample_t *sample) {
    if (sample == NULL) {
        return ESP_ERR_INVALID_ARG;
    }
    for (int i = 0; i < 3; i++) {
        sample->accel_g[i] = 0.0f;
        sample->gyro_dps[i] = 0.0f;
    }
    // TODO: read accel/gyro registers, convert raw counts to g / dps using
    // the chip's full-scale settings and fill the sample.
    return ESP_OK;
}

static const hal_imu_ops_t s_ws_imu_ops = {
    .init = ws_imu_init,
    .read = ws_imu_read,
};

const hal_imu_ops_t *hal_imu_get_ops(void) {
    return &s_ws_imu_ops;
}