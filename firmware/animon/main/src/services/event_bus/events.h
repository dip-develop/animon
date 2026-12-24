// SPDX-License-Identifier: Apache-2.0

/// Event bus: decoupled pub/sub between the three firmware tasks.
///
/// TODO: implement a FreeRTOS queue/message-queue based bus with typed
/// events (sensor samples, state updates, action requests, render commands).