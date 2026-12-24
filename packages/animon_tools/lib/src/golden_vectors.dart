// SPDX-License-Identifier: Apache-2.0

import 'package:animon_core/animon_core.dart';

/// One scripted interaction slot per [eventInterval] steps; the event itself
/// is drawn from the seeded RNG so both write and check modes reproduce it.
const int goldenEventInterval = 10;

/// Number of decimals golden vectors are rounded to (and compared at).
const int goldenDecimals = 6;

double roundGolden(double v) {
  final factor = _pow10(goldenDecimals);
  return (v * factor).round() / factor;
}

/// Rounds every field of [state] to [goldenDecimals]. Write mode must roll
/// out from the rounded state so that check mode — which starts from the
/// rounded values stored in the vectors file — reproduces it bit-for-bit.
PetState roundGoldenState(PetState state) {
  return PetState(
    genome: [for (final g in state.genome) roundGolden(g)],
    ageDays: roundGolden(state.ageDays),
    hunger: roundGolden(state.hunger),
    energy: roundGolden(state.energy),
    health: roundGolden(state.health),
    hygiene: roundGolden(state.hygiene),
    happiness: roundGolden(state.happiness),
    stress: roundGolden(state.stress),
    discipline: roundGolden(state.discipline),
    trust: roundGolden(state.trust),
    timeSinceInteraction: roundGolden(state.timeSinceInteraction),
    circadianOffset: roundGolden(state.circadianOffset),
  );
}

double _pow10(int n) {
  var result = 1.0;
  for (var i = 0; i < n; i++) {
    result *= 10;
  }
  return result;
}

/// Deterministic initial state drawn from [rng]: genome and dynamic fields
/// are uniform in [0, 1), age starts within the first week, and the
/// circadian offset follows the simulator's age-derived convention using the
/// manifest's phase shift.
PetState goldenInitialState(Rng rng, Manifest manifest) {
  final genome = [
    for (var i = 0; i < manifest.genome.genes.length; i++) rng.nextDouble()
  ];
  final ageDays = rng.nextDouble() * 7.0;
  final phaseShift = _param(manifest, 'circadian_offset', 'phase_shift_hours');
  return PetState(
    genome: genome,
    ageDays: ageDays,
    hunger: rng.nextDouble(),
    energy: rng.nextDouble(),
    health: 0.5 + rng.nextDouble() * 0.5,
    hygiene: rng.nextDouble(),
    happiness: rng.nextDouble(),
    stress: rng.nextDouble(),
    discipline: rng.nextDouble(),
    trust: rng.nextDouble(),
    timeSinceInteraction: rng.nextDouble(),
    circadianOffset: circadianOffset(
      hourOfDay: (ageDays * 24.0) % 24.0,
      phaseShiftHours: phaseShift ?? 0.0,
    ),
  );
}

double? _param(Manifest manifest, String inputName, String key) {
  for (final input in manifest.inputs) {
    if (input.name == inputName) {
      final value = input.params[key];
      return value is num ? value.toDouble() : null;
    }
  }
  return null;
}

/// A recorded rollout step: 1-based index, the delta applied, the scripted
/// event (if any) and the resulting 17 inputs rounded to [goldenDecimals].
class GoldenStep {
  const GoldenStep({
    required this.index,
    required this.deltaSeconds,
    required this.event,
    required this.inputs,
  });

  final int index;
  final double deltaSeconds;
  final SimEvent? event;
  final List<double> inputs;
}

/// Replays [steps] timesteps of [timestepSeconds] from [initial], drawing one
/// scripted event every [goldenEventInterval] steps from [rng]. The event
/// schedule is part of the golden contract: firmware replays it identically.
List<GoldenStep> goldenRollout({
  required Simulator simulator,
  required PetState initial,
  required int steps,
  required double timestepSeconds,
  required Rng rng,
}) {
  final result = <GoldenStep>[];
  var state = initial;
  for (var i = 0; i < steps; i++) {
    SimEvent? event;
    if (i % goldenEventInterval == 0) {
      event = SimEvent.values[rng.nextInt(SimEvent.values.length)];
    }
    state = simulator.step(
      state,
      deltaSeconds: timestepSeconds,
      events: event == null ? const {} : {event},
    );
    result.add(GoldenStep(
      index: i + 1,
      deltaSeconds: timestepSeconds,
      event: event,
      inputs: [
        for (final v
            in state.toInputVector(simulator.manifest.simulation.lifespanDays))
          roundGolden(v)
      ],
    ));
  }
  return result;
}

/// Renders the vectors file as YAML. Field order is fixed so regenerated
/// files diff cleanly.
String renderGoldenYaml({
  required String manifestPath,
  required int seed,
  required int timestepSeconds,
  required PetState initial,
  required List<GoldenStep> steps,
}) {
  final buffer = StringBuffer()
    ..writeln('# SPDX-License-Identifier: Apache-2.0')
    ..writeln('# Golden test vectors — generated, do not hand-edit.')
    ..writeln('#')
    ..writeln('# Dart<->C sync protocol (see ARCHITECTURE.md):')
    ..writeln(
        '#   - Produced by `dart run animon_tools:golden_test --manifest <path>')
    ..writeln('#     --seed <n> --steps <k> --out <file>` from animon_core.')
    ..writeln(
        '#   - The firmware test/host replays the same scripted events (one every')
    ..writeln(
        '#     $goldenEventInterval steps, drawn from a xorshift32 RNG seeded with')
    ..writeln(
        '#     `seed`) through its C simulation and compares each step\'s 17 inputs')
    ..writeln('#     against `states[].inputs` within epsilon.')
    ..writeln(
        '#   - Regenerate (never hand-edit) when simulation numerics change, and')
    ..writeln('#     commit the new vectors together with the Dart change.')
    ..writeln('epsilon: 1.0e-5')
    ..writeln('seed: $seed')
    ..writeln('manifest: $manifestPath')
    ..writeln('timestep_seconds: $timestepSeconds')
    ..writeln('steps: ${steps.length}')
    ..writeln('initial_state:')
    ..writeln('  age_days: ${_fmt(initial.ageDays)}')
    ..writeln('  genome: [${initial.genome.map(_fmt).join(', ')}]');

  const fields = [
    'hunger',
    'energy',
    'health',
    'hygiene',
    'happiness',
    'stress',
    'discipline',
    'trust',
    'time_since_interaction',
    'circadian_offset',
  ];
  final values = [
    initial.hunger,
    initial.energy,
    initial.health,
    initial.hygiene,
    initial.happiness,
    initial.stress,
    initial.discipline,
    initial.trust,
    initial.timeSinceInteraction,
    initial.circadianOffset,
  ];
  for (var i = 0; i < fields.length; i++) {
    buffer.writeln('  ${fields[i]}: ${_fmt(values[i])}');
  }

  buffer.writeln('states:');
  for (final step in steps) {
    buffer.writeln('  - step: ${step.index}');
    buffer.writeln('    delta_seconds: ${_fmt(step.deltaSeconds)}');
    buffer.writeln('    event: ${step.event?.name ?? 'none'}');
    buffer.write('    inputs: [');
    buffer.write(step.inputs.map(_fmt).join(', '));
    buffer.writeln(']');
  }
  return buffer.toString();
}

String _fmt(double v) => v.toStringAsFixed(goldenDecimals);

/// Event id used by the flat text export: animon_core's SimEvent declaration
/// order (feed=0, play=1, clean=2, pet=3, noop=4); -1 means no event.
int goldenEventId(SimEvent? event) => event?.index ?? -1;

/// Renders the machine-readable companion format consumed by the firmware
/// host tests (firmware/animon/test/host/). Flat whitespace/comma-separated
/// `key=value` lines with `#` comment headers; same data as [renderGoldenYaml]
/// (the YAML stays the canonical human-facing file). Field order is fixed so
/// regenerated files diff cleanly.
String renderGoldenText({
  required String manifestPath,
  required int seed,
  required int timestepSeconds,
  required PetState initial,
  required List<GoldenStep> steps,
}) {
  final buffer = StringBuffer()
    ..writeln('# SPDX-License-Identifier: Apache-2.0')
    ..writeln(
        '# Golden test vectors — machine-readable export, generated; do not hand-edit.')
    ..writeln('# Companion to the YAML vectors (same seed); regenerate both')
    ..writeln('# together when simulation numerics change.')
    ..writeln(
        '# Dart<->C sync protocol: see ARCHITECTURE.md and the YAML headers.')
    ..writeln(
        '# Line formats (whitespace-separated key=value; lists comma-separated):')
    ..writeln('#   manifest=<repo-relative path>')
    ..writeln('#   seed=<n>')
    ..writeln('#   timestep_seconds=<n>')
    ..writeln('#   steps=<k>')
    ..writeln('#   initial_state age_days=<v> genome=<g0,...,g5> hunger=<v>')
    ..writeln(
        '#     energy=<v> health=<v> hygiene=<v> happiness=<v> stress=<v>')
    ..writeln('#     discipline=<v> trust=<v> time_since_interaction=<v>')
    ..writeln('#     circadian_offset=<v>')
    ..writeln(
        '#   step index=<n> delta_seconds=<v> event=<id> inputs=<v0,...,v16>')
    ..writeln('# Event ids (animon_core SimEvent order): -1=none 0=feed 1=play')
    ..writeln('#   2=clean 3=pet 4=noop')
    ..writeln('manifest=$manifestPath')
    ..writeln('seed=$seed')
    ..writeln('timestep_seconds=$timestepSeconds')
    ..writeln('steps=${steps.length}')
    ..write('initial_state age_days=${_fmt(initial.ageDays)} ')
    ..write('genome=${initial.genome.map(_fmt).join(',')}');
  const fields = [
    'hunger',
    'energy',
    'health',
    'hygiene',
    'happiness',
    'stress',
    'discipline',
    'trust',
    'time_since_interaction',
    'circadian_offset',
  ];
  final values = [
    initial.hunger,
    initial.energy,
    initial.health,
    initial.hygiene,
    initial.happiness,
    initial.stress,
    initial.discipline,
    initial.trust,
    initial.timeSinceInteraction,
    initial.circadianOffset,
  ];
  for (var i = 0; i < fields.length; i++) {
    buffer.write(' ${fields[i]}=${_fmt(values[i])}');
  }
  buffer.writeln();

  for (final step in steps) {
    buffer
      ..write('step index=${step.index}')
      ..write(' delta_seconds=${_fmt(step.deltaSeconds)}')
      ..write(' event=${goldenEventId(step.event)}')
      ..write(' inputs=${step.inputs.map(_fmt).join(',')}')
      ..writeln();
  }
  return buffer.toString();
}

/// Compares a replayed rollout against parsed vectors-file steps. Returns one
/// human-readable error per mismatch (empty list = match). Comparison is at
/// [goldenDecimals] precision on both sides.
List<String> checkGoldenSteps({
  required List<GoldenStep> produced,
  required List<Map<Object?, Object?>> recorded,
}) {
  final errors = <String>[];
  if (produced.length != recorded.length) {
    errors.add('step count mismatch: produced ${produced.length}, '
        'recorded ${recorded.length}');
    return errors;
  }
  for (var i = 0; i < produced.length; i++) {
    final p = produced[i];
    final r = recorded[i];
    if (r['step'] != p.index) {
      errors.add('step ${p.index}: index mismatch (recorded ${r['step']})');
    }
    final recordedEvent = r['event'];
    final producedEvent = p.event?.name ?? 'none';
    if ('$recordedEvent' != producedEvent) {
      errors.add('step ${p.index}: event mismatch (produced $producedEvent, '
          'recorded $recordedEvent)');
    }
    final inputs = r['inputs'];
    if (inputs is! List || inputs.length != p.inputs.length) {
      errors.add('step ${p.index}: inputs length mismatch');
      continue;
    }
    for (var j = 0; j < p.inputs.length; j++) {
      final expected = roundGolden((inputs[j] as num).toDouble());
      if ((expected - p.inputs[j]).abs() > 1e-9) {
        errors.add('step ${p.index}: input[$j] mismatch (produced '
            '${p.inputs[j]}, recorded ${inputs[j]})');
      }
    }
  }
  return errors;
}
