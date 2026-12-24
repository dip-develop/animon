// SPDX-License-Identifier: Apache-2.0

import '../manifest/manifest.dart';
import '../model/pet_state.dart';
import 'circadian.dart';
import 'decay_rules.dart';

/// Caregiver actions the simulator understands. The golden-vector tooling and
/// (later) the firmware drive state with these; effects are documented on
/// [Simulator.applyEvent].
enum SimEvent { feed, play, clean, pet, noop }

/// Deterministic, manifest-driven tick simulation of Animon needs.
///
/// Every coefficient comes from the [Manifest] (`simulation.decay` via
/// [DecayParams], `simulation.timestep_seconds`, `simulation.lifespan_days`,
/// `simulation.offline_catchup.max_steps_per_boot` and the input-spec
/// normalization params); there are no hardcoded rates. The C firmware must
/// mirror these equations 1:1 — golden vectors in examples/test_vectors/ are
/// the sync contract (see ARCHITECTURE.md).
class Simulator {
  Simulator(this.manifest)
      : _decay = DecayParams.from(manifest.simulation.decay),
        _fullScaleHours = _inputParam(
                manifest, 'time_since_interaction', 'full_scale_hours') ??
            24.0,
        _phaseShiftHours =
            _inputParam(manifest, 'circadian_offset', 'phase_shift_hours') ??
                0.0 {
    if (!manifest.genome.genes.any((g) => g.name == _decay.metabolismGene)) {
      throw FormatException(
          'simulation.decay.hunger_per_hour.genome_modifier.gene: unknown '
          'gene "${_decay.metabolismGene}"');
    }
  }

  final Manifest manifest;
  final DecayParams _decay;
  final double _fullScaleHours;
  final double _phaseShiftHours;

  static double? _inputParam(
      Manifest manifest, String inputName, String paramKey) {
    for (final input in manifest.inputs) {
      if (input.name == inputName) {
        final value = input.params[paramKey];
        return value is num ? value.toDouble() : null;
      }
    }
    return null;
  }

  /// Advances [state] by [deltaSeconds] of simulated time.
  ///
  /// Hourly rates are scaled by deltaSeconds / 3600. Order within a step is
  /// fixed (firmware must match): events first, then decay, then age/clock
  /// updates. [events] default to no interaction; any non-noop event resets
  /// time_since_interaction to 0.
  PetState step(
    PetState state, {
    required double deltaSeconds,
    Set<SimEvent> events = const {},
  }) {
    final hours = deltaSeconds / 3600.0;
    var next = applyEvent(state, events);

    // Hunger: base rate scaled by the metabolism gene, per
    // hunger_per_hour.genome_modifier (rate = base * (1 + gene * strength)).
    final metabolism = next.genome[manifest.genome.genes
        .indexWhere((g) => g.name == _decay.metabolismGene)];
    final hungerRate =
        _decay.hungerBase * (1.0 + metabolism * _decay.metabolismStrength);

    // Energy regen, penalized by stress while awake:
    // rate = base * (1 - awake_penalty_stress * stress).
    final energyRate = _decay.energyRegenBase *
        (1.0 - _decay.awakePenaltyStress * next.stress);

    // Health drains only while a health_drain threshold is breached:
    // hunger above hunger_threshold OR hygiene below hygiene_threshold.
    final healthDrained = next.hunger > _decay.healthHungerThreshold ||
        next.hygiene < _decay.healthHygieneThreshold;

    // Happiness drifts toward the neutral value 0.5, and accrues the
    // neglect_penalty per hour once time_since_interaction is saturated.
    final gap = 0.5 - next.happiness;
    final maxDrift = _decay.happinessNeutralRate * hours;
    final drift =
        gap.abs() <= maxDrift ? gap : (gap > 0 ? maxDrift : -maxDrift);
    final neglect =
        next.timeSinceInteraction >= 1.0 ? _decay.neglectPenalty * hours : 0.0;

    // Local hour of day advances with the pet's age (midnight at birth), so
    // circadian phase is a pure function of state — replayable without a
    // wall clock. Firmware maps RTC time onto this same convention.
    final ageDays = next.ageDays + deltaSeconds / 86400.0;
    final hourOfDay = (ageDays * 24.0) % 24.0;

    return next.copyWith(
      ageDays: ageDays,
      hunger: next.hunger + hungerRate * hours,
      energy: next.energy + energyRate * hours,
      hygiene: next.hygiene - _decay.hygieneDecayBase * hours,
      health:
          healthDrained ? next.health - _decay.healthDrainRate * hours : null,
      stress: next.stress - _decay.stressRelaxBase * hours,
      happiness: next.happiness + drift + neglect,
      timeSinceInteraction: next.timeSinceInteraction + hours / _fullScaleHours,
      circadianOffset: circadianOffset(
          hourOfDay: hourOfDay, phaseShiftHours: _phaseShiftHours),
    );
  }

  /// Applies caregiver [events] to [state]. Minimal effects (firmware must
  /// mirror); constants come from the manifest where they exist:
  /// - feed: hunger reduced by 0.25 (no manifest coefficient exists for
  ///   feeding; documented constant).
  /// - play: happiness += happiness_drift.stimuli.play.
  /// - clean: hygiene increased by 0.30 (documented constant).
  /// - pet: happiness += happiness_drift.stimuli.petting.
  /// - noop: no effect.
  /// Any non-noop event also resets time_since_interaction to 0.
  PetState applyEvent(PetState state, Set<SimEvent> events) {
    if (events.isEmpty) return state;
    var next = state;
    if (events.contains(SimEvent.feed)) {
      next = next.copyWith(hunger: next.hunger - 0.25);
    }
    if (events.contains(SimEvent.play)) {
      next = next.copyWith(happiness: next.happiness + _decay.stimuliPlay);
    }
    if (events.contains(SimEvent.clean)) {
      next = next.copyWith(hygiene: next.hygiene + 0.30);
    }
    if (events.contains(SimEvent.pet)) {
      next = next.copyWith(happiness: next.happiness + _decay.stimuliPetting);
    }
    final interacted = events.any((e) => e != SimEvent.noop);
    if (interacted) {
      next = next.copyWith(timeSinceInteraction: 0.0);
    }
    return next;
  }

  /// Replays [total] of offline time in fixed [timestepSeconds] increments,
  /// capped at `simulation.offline_catchup.max_steps_per_boot` steps (excess
  /// time is dropped, not compressed). Returns the final state.
  PetState catchUp(
    PetState start, {
    required Duration total,
    required double timestepSeconds,
  }) {
    if (timestepSeconds <= 0) {
      throw ArgumentError.value(timestepSeconds, 'timestepSeconds');
    }
    final maxSteps = manifest.simulation.offlineCatchup.maxStepsPerBoot;
    var steps = (total.inMilliseconds / 1000.0 / timestepSeconds).floor();
    if (steps > maxSteps) steps = maxSteps;
    var state = start;
    for (var i = 0; i < steps; i++) {
      state = step(state, deltaSeconds: timestepSeconds);
    }
    return state;
  }
}
