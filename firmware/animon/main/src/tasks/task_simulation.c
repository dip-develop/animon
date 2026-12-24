// SPDX-License-Identifier: Apache-2.0

/// Simulation task: advances pet state each timestep and runs model inference.
///
/// Mirrors animon_core numerics 1:1 (golden-vector protocol, see
/// ARCHITECTURE.md). Owns pet_state_t; sensors never touch it directly, they
/// only publish normalized inputs on the bus.

#include "esp_err.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "services/ai/model_runner.h"
#include "services/event_bus/event_bus.h"
#include "services/simulation/pet_state.h"
#include "tasks/task_simulation.h"

static const char *TAG = "task_sim";

/// Inference plus simulation stepping; moderate stack is enough.
#define TASK_SIMULATION_STACK_SIZE 4096
/// Below UI, above sensors: state must stay timely but never preempts input.
#define TASK_SIMULATION_PRIORITY 4

/// Simulation tick period. Manifest `simulation.timestep_seconds` is 60 s of
/// pet time; the wall-clock tick below only schedules the step - the actual
/// delta comes from elapsed real time so slow ticks still catch up.
#define TASK_SIMULATION_TICK_MS 1000

static void task_simulation_loop(event_bus_subscription_t *subscription,
                                 pet_state_t *state) {
    event_t event;
    // TODO: seed from RTC wall clock at boot; the step delta comes from
    // elapsed real time so slow ticks still catch up.
    uint32_t last_step_ms = 0;
    (void)state;         // Used once pet_state_step lands (TODO below).
    (void)last_step_ms;  // Used once delta-based stepping lands (TODO below).
    for (;;) {
        // TODO: offline catch-up - on first boot read the RTC (hal_rtc),
        // compute elapsed seconds since the last persisted step and replay up
        // to manifest `simulation.offline_catchup.max_steps_per_boot` steps
        // before entering the live loop.
        if (event_bus_consume(subscription, &event, pdMS_TO_TICKS(TASK_SIMULATION_TICK_MS)) ==
            ESP_OK) {
            switch (event.type) {
            case EV_TOUCH:
            case EV_SHAKE:
            case EV_TILT:
            case EV_BUTTON:
                // TODO: feed the interaction into pet_state_step as stimulus
                // (happiness/stress/trust effects per manifest decay rules).
                break;
            case EV_SIM_STATE_CHANGED:
                // Self-echo guard only; state changes originate here.
                break;
            default:
                break;
            }
        }

        // TODO: delta_t = (now - last_step_ms) / 1000, clamped to the catch-up
        // budget; call pet_state_step(state, delta_t).
        // TODO: build the 17-float input vector from state->inputs and call
        // model_run(); on success publish EV_AI_ACTION with the argmax of head
        // A (0..6) and head-B urgency/mood_valence scaled by 1000.
        // TODO: persist state to NVS every N steps and on shutdown so the RTC
        // catch-up above has a baseline.
        last_step_ms += TASK_SIMULATION_TICK_MS;
    }
}

static void task_simulation_task(void *arg) {
    (void)arg;
    static pet_state_t state;
    event_bus_subscription_t *subscription = event_bus_subscribe();
    if (subscription == NULL) {
        ESP_LOGE(TAG, "no event bus subscription available");
        vTaskDelete(NULL);
        return;
    }
    // TODO: pet_state_init(&state, genome snapshot from NVS/storage).
    ESP_LOGI(TAG, "simulation task running");
    task_simulation_loop(subscription, &state);
}

void task_simulation_start(void) {
    xTaskCreate(task_simulation_task, "task_sim", TASK_SIMULATION_STACK_SIZE, NULL,
                TASK_SIMULATION_PRIORITY, NULL);
}