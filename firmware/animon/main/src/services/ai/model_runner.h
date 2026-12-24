// SPDX-License-Identifier: Apache-2.0

/// Model runner interface: 17-in / 9-out inference on the INT8 artifact.
///
/// The backend is planned to be TFLM (Micro) with an ESP-DL alternative,
/// selected by manifest `model.quantization.target_runtime`
/// (docs/model_contract.md). Callers pass normalized floats; quantization to
/// int8 happens inside the runner.

#ifndef SERVICES_AI_MODEL_RUNNER_H_
#define SERVICES_AI_MODEL_RUNNER_H_

#include <stdint.h>

#include "esp_err.h"

#ifdef __cplusplus
extern "C" {
#endif

/// Contract sizes; must match pet_state.h and docs/model_contract.md.
#define MODEL_INPUT_SIZE 17
#define MODEL_OUTPUT_SIZE 9

/// Loads the INT8 model artifact (flatbuffer) and verifies its metadata
/// sidecar against the active manifest hash. Call once before model_run.
esp_err_t model_runner_init(void);

/// Runs one inference: `inputs` holds MODEL_INPUT_SIZE normalized floats in
/// index order 0..16, `outputs` receives MODEL_OUTPUT_SIZE floats (head A
/// softmax 0..6, head B sigmoids 7..8). Not reentrant; task_simulation is the
/// only caller.
esp_err_t model_run(const float *inputs, float *outputs);

/// Releases tensor arena / model buffers.
esp_err_t model_runner_deinit(void);

#ifdef __cplusplus
}
#endif

#endif  // SERVICES_AI_MODEL_RUNNER_H_