// SPDX-License-Identifier: Apache-2.0

/// UI task: renders the pet on the AMOLED display and polls touch input.
///
/// TODO: create a FreeRTOS task (high priority) that reads render commands
/// from the event bus, drives hal_display, and publishes touch events.
void task_ui_start(void);