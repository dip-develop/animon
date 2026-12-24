// SPDX-License-Identifier: Apache-2.0

/// UI task: renders the pet on the 466x466 AMOLED and reacts to bus events.
///
/// Owns all display access; nothing else may call hal_display. Rendering must
/// stay non-blocking: partial redraws driven by EV_DISPLAY_DIRTY regions and
/// LVGL-style invalidation, never a full-panel flush per frame.

#include "esp_err.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "services/event_bus/event_bus.h"
#include "tasks/task_ui.h"

static const char *TAG = "task_ui";

/// Rendering is display-bound and buffer-hungry; keep the stack generous.
#define TASK_UI_STACK_SIZE 8192
/// Highest of the three tasks: dropped frames are visible to the user.
#define TASK_UI_PRIORITY 5

/// TODO: once the UI service lands, render pet sprites/animations from
/// ui_service.h on top of hal_display; for now the loop only demonstrates
/// the event-driven skeleton.
static void task_ui_loop(event_bus_subscription_t *subscription) {
    event_t event;
    for (;;) {
        if (event_bus_consume(subscription, &event, pdMS_TO_TICKS(100)) != ESP_OK) {
            // TODO: idle-time animation tick (breathing blink etc.) here.
            continue;
        }
        switch (event.type) {
        case EV_DISPLAY_DIRTY:
            // TODO: redraw only event.payload.display_dirty region via
            // hal_display_get_ops()->blit(); skip when `full` is set and the
            // whole panel must be recomposed.
            break;
        case EV_SIM_STATE_CHANGED:
            // TODO: update on-screen pet stats/expression from the changed
            // input value, then mark the affected region dirty.
            break;
        case EV_AI_ACTION:
            // TODO: play the animation for the chosen action (feed/play/...).
            break;
        default:
            // UI ignores sensor-level events; touch is published by
            // task_sensors and consumed here only for gesture feedback.
            break;
        }
    }
}

static void task_ui_task(void *arg) {
    (void)arg;
    event_bus_subscription_t *subscription = event_bus_subscribe();
    if (subscription == NULL) {
        ESP_LOGE(TAG, "no event bus subscription available");
        vTaskDelete(NULL);
        return;
    }
    ESP_LOGI(TAG, "UI task running");
    task_ui_loop(subscription);
}

void task_ui_start(void) {
    // TODO: nothing board-specific here; display init happens in hal_init().
    xTaskCreate(task_ui_task, "task_ui", TASK_UI_STACK_SIZE, NULL, TASK_UI_PRIORITY,
                NULL);
}