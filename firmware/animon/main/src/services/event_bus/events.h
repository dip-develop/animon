// SPDX-License-Identifier: Apache-2.0

/// Event bus message definitions.
///
/// Fixed-size, POD events copied through FreeRTOS queues between the three
/// firmware tasks (see ARCHITECTURE.md "Firmware: 3 FreeRTOS tasks"). Never
/// grow this struct with pointers or variable-length data: every event must
/// stay copyable by value so queue semantics remain trivial.

#ifndef SERVICES_EVENT_BUS_EVENTS_H_
#define SERVICES_EVENT_BUS_EVENTS_H_

#include <stdint.h>

#include "esp_err.h"

#ifdef __cplusplus
extern "C" {
#endif

/// All system events travelling on the bus. Values are part of the wire
/// format of golden-vector replays; append new types, never reorder.
typedef enum {
    EV_TOUCH = 0,          ///< Capacitive touch point or gesture (from task_sensors).
    EV_SHAKE,              ///< IMU shake detected (from task_sensors).
    EV_TILT,               ///< IMU tilt/orientation change (from task_sensors).
    EV_BUTTON,             ///< Physical button press/release (from task_sensors).
    EV_AUDIO_WAKE,         ///< On-device wake-word / sound trigger fired.
    EV_TICK_1S,            ///< One-second simulation tick (from task_simulation).
    EV_SIM_STATE_CHANGED,  ///< A pet input value changed (from task_simulation).
    EV_AI_ACTION,          ///< Model inference produced an action (from task_simulation).
    EV_DISPLAY_DIRTY,      ///< Region of the display needs a redraw (any task).
} event_type_t;

/// Touch payload: pixel coordinates on the 466x466 panel.
typedef struct {
    uint16_t x;
    uint16_t y;
} event_touch_payload_t;

/// Shake payload: `intensity` is 0..100 (percent of the shake threshold).
typedef struct {
    int16_t intensity;
} event_shake_payload_t;

/// Tilt payload: `axis` 0=x, 1=y, 2=z; `angle_deg` signed device tilt.
typedef struct {
    int8_t axis;
    int16_t angle_deg;
} event_tilt_payload_t;

/// Button payload: `button_id` board-defined, `pressed` 1 = down, 0 = up.
typedef struct {
    uint8_t button_id;
    uint8_t pressed;
} event_button_payload_t;

/// Audio wake payload: detector confidence scaled to 0..255.
typedef struct {
    uint8_t confidence;
} event_audio_wake_payload_t;

/// Simulation state change: one input index (see pet_input_index_t) with its
/// new normalized value scaled by 1000 (e.g. 0.42 -> 420).
typedef struct {
    uint8_t input_index;
    int16_t value_milli;
} event_sim_state_payload_t;

/// AI action: `action_index` is the argmax of softmax head A (0..6),
/// `urgency_milli`/`mood_valence_milli` are head-B sigmoids scaled by 1000.
typedef struct {
    uint8_t action_index;
    int16_t urgency_milli;
    int16_t mood_valence_milli;
} event_ai_action_payload_t;

/// Dirty region for partial redraws; `full` = 1 means the whole panel.
typedef struct {
    uint8_t full;
    uint16_t x;
    uint16_t y;
    uint16_t w;
    uint16_t h;
} event_display_dirty_payload_t;

/// One bus message. `payload` is valid only for the member matching `type`.
typedef struct {
    event_type_t type;
    uint32_t timestamp_ms;  ///< xTaskGetTickCount()-derived, ms since boot.
    union {
        event_touch_payload_t touch;
        event_shake_payload_t shake;
        event_tilt_payload_t tilt;
        event_button_payload_t button;
        event_audio_wake_payload_t audio_wake;
        event_sim_state_payload_t sim_state;
        event_ai_action_payload_t ai_action;
        event_display_dirty_payload_t display_dirty;
    } payload;
} event_t;

#ifdef __cplusplus
}
#endif

#endif  // SERVICES_EVENT_BUS_EVENTS_H_