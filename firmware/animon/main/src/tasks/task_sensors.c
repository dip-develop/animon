// SPDX-License-Identifier: Apache-2.0

/// Sensors task: samples IMU/RTC and normalizes raw readings into inputs.
///
/// TODO: create a FreeRTOS task (low priority) that polls hal_imu/hal_rtc,
/// normalizes values per the manifest normalization rules and publishes them
/// on the event bus for the simulation task.
void task_sensors_start(void);