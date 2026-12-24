// SPDX-License-Identifier: Apache-2.0

/// AI service: loads the INT8 model artifact and runs inference.
///
/// TODO: implement TFLM/ESP-DL backend selection (manifest
/// model.quantization.target_runtime), artifact hash verification against the
/// active manifest, and a 17-in / 9-out inference call.