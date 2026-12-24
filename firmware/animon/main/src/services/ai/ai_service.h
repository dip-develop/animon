// SPDX-License-Identifier: Apache-2.0

/// AI service facade (see model_runner.h for the inference interface).
///
/// Responsibilities that will live here once the backend lands:
/// - artifact loading and manifest-hash verification against the active
///   manifest (firmware refuses mismatches, docs/model_contract.md),
/// - runtime selection between TFLM and ESP-DL per manifest
///   `model.quantization.target_runtime`,
/// - inference scheduling for task_simulation (17-in / 9-out).
///
/// The raw inference call is `model_run()` in model_runner.h; this header
/// stays documentation-only until the facade functions are needed.