// SPDX-License-Identifier: Apache-2.0

/// Sensors task: samples IMU/touch/audio/buttons and publishes bus events.
///
/// Strictly read-only with respect to the pet: this task normalizes raw
/// readings and publishes events, but NEVER writes pet_state directly - only
/// task_simulation mutates state (single-writer rule).

#include "esp_err.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "hal/hal.h"
#include "services/event_bus/event_bus.h"
#include "tasks/task_sensors.h"

static const char *TAG = "task_sensors";

/// Polling loop is shallow; smallest stack of the three tasks.
#define TASK_SENSORS_STACK_SIZE 3072
/// Lowest priority: input latency tolerance is tens of milliseconds.
#define TASK_SENSORS_PRIORITY 2

/// IMU/touch polling period in ms. Fast enough for shake detection, slow
/// enough to leave CPU for rendering and inference.
#define TASK_SENSORS_POLL_MS 20

static void task_sensors_loop(event_bus_subscription_t *subscription) {
    (void)subscription;
    for (;;) {
        // TODO: poll hal_imu_get_ops()->read_accel() and derive:
        //   - EV_SHAKE when the high-pass magnitude crosses the threshold
        //     (publish intensity 0..100),
        //   - EV_TILT when the dominant axis angle changes beyond hysteresis.
        // TODO: poll hal_touch_get_ops()->read() and publish EV_TOUCH with
        // pixel coordinates (tap) or gesture id (swipe/long-press).
        // TODO: poll hal_audio_get_ops() wake-word detector and publish
        // EV_AUDIO_WAKE with confidence 0..255.
        // TODO: read physical buttons via the board button driver and publish
        // EV_BUTTON on press/release edges only.
        // TODO: normalize IMU readings per manifest normalization rules before
        // they are consumed as model inputs by task_simulation.
        vTaskDelay(pdMS_TO_TICKS(TASK_SENSORS_POLL_MS));
    }
}

static void task_sensors_task(void *arg) {
    (void)arg;
    event_bus_subscription_t *subscription = event_bus_subscribe();
    if (subscription == NULL) {
        ESP_LOGE(TAG, "no event bus subscription available");
        vTaskDelete(NULL);
        return;
    }
    ESP_LOGI(TAG, "sensors task running");
    task_sensors_loop(subscription);
}

void task_sensors_start(void) {
    xTaskCreate(task_sensors_task, "task_sensors", TASK_SENSORS_STACK_SIZE, NULL,
                TASK_SENSORS_PRIORITY, NULL);
}