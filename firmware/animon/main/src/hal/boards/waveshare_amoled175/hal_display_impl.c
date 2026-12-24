// SPDX-License-Identifier: Apache-2.0

/// Waveshare ESP32-S3-Touch-AMOLED-1.75 display driver (stub).
///
/// 466x466 QSPI AMOLED panel. Only hal/include headers may be used here so
/// services stay board-agnostic (see docs/hardware/migration_notes.md).

#include <stddef.h>

#include "hal/hal_display.h"

static esp_err_t ws_display_init(void) {
    // TODO: bring up the QSPI peripheral, reset the panel controller and run
    // its init command sequence (controller part number per board schematic,
    // TBD), then configure the LVGL port (draw buffer in PSRAM, RGB565).
    return ESP_OK;
}

static esp_err_t ws_display_get_size(uint16_t *width, uint16_t *height) {
    // TODO: report the native 466x466 resolution.
    if (width != NULL) {
        *width = 466;
    }
    if (height != NULL) {
        *height = 466;
    }
    return ESP_OK;
}

static esp_err_t ws_display_blit(uint16_t x, uint16_t y, uint16_t w, uint16_t h,
                                 const hal_color_t *pixels) {
    (void)x;
    (void)y;
    (void)w;
    (void)h;
    (void)pixels;
    // TODO: DMA-transfer the RGB565 block to panel memory at (x, y) via the
    // controller's address-window command; clip against 466x466.
    return ESP_OK;
}

static esp_err_t ws_display_fill(hal_color_t color) {
    (void)color;
    // TODO: fill the full panel with one RGB565 color (boot splash / clear).
    return ESP_OK;
}

static esp_err_t ws_display_set_power(bool on) {
    (void)on;
    // TODO: send display sleep-on/off commands plus backlight/amp control.
    return ESP_OK;
}

static const hal_display_ops_t s_ws_display_ops = {
    .init = ws_display_init,
    .get_size = ws_display_get_size,
    .blit = ws_display_blit,
    .fill = ws_display_fill,
    .set_power = ws_display_set_power,
};

const hal_display_ops_t *hal_display_get_ops(void) {
    return &s_ws_display_ops;
}