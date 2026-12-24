// SPDX-License-Identifier: Apache-2.0

/// Host stub of ESP-IDF's esp_err.h so simulation sources compile with plain
/// gcc outside ESP-IDF. Values mirror the real header; only the codes used by
/// the simulation service are defined here — extend as firmware code grows.

#ifndef HOST_STUB_ESP_ERR_H_
#define HOST_STUB_ESP_ERR_H_

typedef int esp_err_t;

#define ESP_OK 0
#define ESP_ERR_NO_MEM 0x101
#define ESP_ERR_INVALID_ARG 0x102
#define ESP_ERR_INVALID_STATE 0x103
#define ESP_ERR_INVALID_SIZE 0x104
#define ESP_ERR_NOT_FOUND 0x105
#define ESP_ERR_NOT_SUPPORTED 0x106

#endif  // HOST_STUB_ESP_ERR_H_