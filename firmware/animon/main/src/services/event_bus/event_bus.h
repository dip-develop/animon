// SPDX-License-Identifier: Apache-2.0

/// Event bus: decoupled pub/sub between the three firmware tasks.
///
/// One FreeRTOS queue per subscriber; `event_bus_publish` broadcasts a copy of
/// the event to every live subscription. Tasks subscribe once at start-up and
/// consume in their main loop. Subscriptions come from a small fixed pool, so
/// no dynamic allocation happens after boot.

#ifndef SERVICES_EVENT_BUS_EVENT_BUS_H_
#define SERVICES_EVENT_BUS_EVENT_BUS_H_

#include <stdint.h>

#include "esp_err.h"
#include "freertos/FreeRTOS.h"
#include "services/event_bus/events.h"

#ifdef __cplusplus
extern "C" {
#endif

/// Maximum number of concurrent subscribers (one per task, plus headroom).
#define EVENT_BUS_MAX_SUBSCRIBERS 4

/// Queue depth per subscriber. Events are small and tasks consume quickly;
/// a full queue drops the oldest event (see TODO in event_bus.c).
#define EVENT_BUS_QUEUE_LENGTH 32

/// Opaque subscription handle returned by `event_bus_subscribe`.
typedef struct event_bus_subscription_s event_bus_subscription_t;

/// Creates the internal subscriber pool and broadcast bookkeeping.
/// Must be called once from app_main before any task starts.
esp_err_t event_bus_init(void);

/// Reserves a subscription from the fixed pool.
/// Returns NULL when the pool is exhausted or the bus is not initialised.
event_bus_subscription_t *event_bus_subscribe(void);

/// Releases a subscription and clears its queue. Safe to call with NULL.
void event_bus_unsubscribe(event_bus_subscription_t *subscription);

/// Copies `event` into every live subscriber queue (non-blocking per queue;
/// drops on overflow). Callable from any task context, not from ISRs.
esp_err_t event_bus_publish(const event_t *event);

/// Blocks up to `timeout_ticks` for the next event of this subscription.
/// Returns ESP_OK and fills `out`, or ESP_ERR_TIMEOUT when no event arrived.
esp_err_t event_bus_consume(event_bus_subscription_t *subscription, event_t *out,
                            TickType_t timeout_ticks);

#ifdef __cplusplus
}
#endif

#endif  // SERVICES_EVENT_BUS_EVENT_BUS_H_