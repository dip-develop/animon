// SPDX-License-Identifier: Apache-2.0

/// HAL: audio abstraction (board implementations in hal/boards/<board>/).
///
/// Covers pet vocalisations (tones/beeps through the speaker amp) and the
/// optional on-device wake-word detection path (mic -> detector).

#ifndef HAL_HAL_AUDIO_H_
#define HAL_HAL_AUDIO_H_

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "esp_err.h"

#ifdef __cplusplus
extern "C" {
#endif

/// Function table implemented by the selected board's audio driver.
typedef struct {
    /// Initializes codec/amp and I2S (or PWM) output paths.
    esp_err_t (*init)(void);
    /// Plays a simple tone; `freq_hz` 0 stops playback. Non-blocking: the
    /// tone is queued on the output stream.
    esp_err_t (*play_tone)(uint32_t freq_hz, uint32_t duration_ms,
                           uint8_t volume_0_100);
    /// Queues raw PCM for a recorded vocalisation sample.
    esp_err_t (*play_pcm)(const int16_t *samples, size_t sample_count,
                          uint32_t sample_rate_hz, uint8_t volume_0_100);
    /// Polls the wake-word detector; `confidence` 0..255, true when a wake
    /// event fired since the last call. task_sensors turns this into
    /// EV_AUDIO_WAKE.
    esp_err_t (*poll_wake)(bool *detected, uint8_t *confidence);
} hal_audio_ops_t;

/// Returns the ops of the board selected via Kconfig. Never NULL once
/// `hal_init()` succeeded.
const hal_audio_ops_t *hal_audio_get_ops(void);

#ifdef __cplusplus
}
#endif

#endif  // HAL_HAL_AUDIO_H_