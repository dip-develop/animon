// SPDX-License-Identifier: Apache-2.0

/// Waveshare ESP32-S3-Touch-AMOLED-1.75 audio driver (stub).
///
/// Mic input + speaker amp output path; tone/PCM playback for pet
/// vocalisations and optional wake-word detection. Only hal/include headers
/// may be used here.

#include "hal/hal_audio.h"

static esp_err_t ws_audio_init(void) {
    // TODO: configure the I2S (or PWM) output toward the speaker amp, the mic
    // input path and the amp enable GPIO; load wake-word model if enabled.
    return ESP_OK;
}

static esp_err_t ws_audio_play_tone(uint32_t freq_hz, uint32_t duration_ms,
                                    uint8_t volume_0_100) {
    (void)freq_hz;
    (void)duration_ms;
    (void)volume_0_100;
    // TODO: synthesize the tone into a ring buffer and stream it via I2S;
    // freq_hz == 0 stops current playback.
    return ESP_OK;
}

static esp_err_t ws_audio_play_pcm(const int16_t *samples, size_t sample_count,
                                   uint32_t sample_rate_hz, uint8_t volume_0_100) {
    (void)samples;
    (void)sample_count;
    (void)sample_rate_hz;
    (void)volume_0_100;
    // TODO: queue raw PCM for playback with the given sample rate/volume.
    return ESP_OK;
}

static esp_err_t ws_audio_poll_wake(bool *detected, uint8_t *confidence) {
    if (detected == NULL || confidence == NULL) {
        return ESP_ERR_INVALID_ARG;
    }
    *detected = false;
    *confidence = 0;
    // TODO: run the wake-word detector over recent mic frames and report a
    // one-shot detection plus confidence 0..255.
    return ESP_OK;
}

static const hal_audio_ops_t s_ws_audio_ops = {
    .init = ws_audio_init,
    .play_tone = ws_audio_play_tone,
    .play_pcm = ws_audio_play_pcm,
    .poll_wake = ws_audio_poll_wake,
};

const hal_audio_ops_t *hal_audio_get_ops(void) {
    return &s_ws_audio_ops;
}