// SPDX-License-Identifier: Apache-2.0

/// TFLM backend for the model runner interface (stub).
///
/// Planned: TensorFlow Lite Micro with an int8-quantized MLP artifact
/// (17 -> [32, 32] -> softmax(7) + sigmoid(2)); see services/ai/model_data/
/// README.md for the artifact and meta.json contract.

#include <stddef.h>

#include "esp_err.h"
#include "services/ai/model_runner.h"

esp_err_t model_runner_init(void) {
    // TODO: load the flatbuffer artifact from storage (spiffs partition or
    // embedded blob), allocate the TFLM tensor arena, and verify meta.json's
    // manifest_hash against the active manifest - refuse to run on mismatch
    // (docs/model_contract.md "Artifact").
    return ESP_OK;
}

esp_err_t model_run(const float *inputs, float *outputs) {
    if (inputs == NULL || outputs == NULL) {
        return ESP_ERR_INVALID_ARG;
    }
    // TODO: quantize inputs to int8 with the artifact's scale/zero-point,
    // invoke the TFLM interpreter, dequantize head A (softmax 0..6) and head
    // B (sigmoid 7..8) into outputs. Fall back to ESP_ERR_NOT_SUPPORTED while
    // the backend is unimplemented so callers can log instead of crashing.
    return ESP_ERR_NOT_SUPPORTED;
}

esp_err_t model_runner_deinit(void) {
    // TODO: free the tensor arena and interpreter state.
    return ESP_OK;
}