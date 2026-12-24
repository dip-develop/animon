// SPDX-License-Identifier: Apache-2.0

/// Simulation task: advances pet state each timestep and runs model inference.
///
/// TODO: create a FreeRTOS task (medium priority) that ticks the simulation
/// (mirroring animon_core numerics), feeds the 17-input vector to the INT8
/// model via services/ai, and publishes state/action events on the bus.
void task_simulation_start(void);