// SPDX-License-Identifier: Apache-2.0

#include <stdbool.h>
#include <string.h>

#include "esp_err.h"
#include "freertos/queue.h"
#include "services/event_bus/event_bus.h"

/// Subscriber pool state. Fixed size so the bus never allocates at runtime.
typedef struct {
    QueueHandle_t queue;
    bool in_use;
} subscriber_slot_t;

static subscriber_slot_t s_subscribers[EVENT_BUS_MAX_SUBSCRIBERS];
static bool s_bus_ready = false;

esp_err_t event_bus_init(void) {
    // TODO: create one FreeRTOS queue per slot with EVENT_BUS_QUEUE_LENGTH
    // items of sizeof(event_t), mark all slots free and set s_bus_ready.
    memset(s_subscribers, 0, sizeof(s_subscribers));
    s_bus_ready = true;
    return ESP_OK;
}

event_bus_subscription_t *event_bus_subscribe(void) {
    // TODO: find a free slot, create its queue (xQueueCreate with
    // EVENT_BUS_QUEUE_LENGTH x sizeof(event_t)), mark it in use and return
    // the slot cast to event_bus_subscription_t*. Return NULL when the pool
    // is exhausted or the bus was never initialised.
    (void)s_bus_ready;
    return NULL;
}

void event_bus_unsubscribe(event_bus_subscription_t *subscription) {
    // TODO: delete the subscription's queue, free its slot and reset it so a
    // later subscribe() can reuse it. Ignore NULL input.
    (void)subscription;
}

esp_err_t event_bus_publish(const event_t *event) {
    if (event == NULL || !s_bus_ready) {
        return ESP_ERR_INVALID_ARG;
    }
    // TODO: iterate over live slots and xQueueSend each copy of *event with
    // a zero timeout. On a full queue drop the oldest event (xQueueReset or
    // receive-then-send) so producers never block on a stalled consumer, and
    // count drops for diagnostics.
    return ESP_OK;
}

esp_err_t event_bus_consume(event_bus_subscription_t *subscription, event_t *out,
                            TickType_t timeout_ticks) {
    if (subscription == NULL || out == NULL) {
        return ESP_ERR_INVALID_ARG;
    }
    // TODO: xQueueReceive from the subscription's queue with timeout_ticks;
    // map pdTRUE -> ESP_OK and pdFALSE -> ESP_ERR_TIMEOUT.
    (void)timeout_ticks;
    return ESP_ERR_TIMEOUT;
}