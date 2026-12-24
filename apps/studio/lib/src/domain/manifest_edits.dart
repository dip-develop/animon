// SPDX-License-Identifier: Apache-2.0

import 'package:animon_core/animon_core.dart';

/// One slider-editable simulation coefficient from the manifest's
/// `simulation.decay` block. [path] is dotted relative to `simulation.decay`
/// (e.g. `hunger_per_hour.base`, `happiness_drift.stimuli.play`) and matches
/// the keys [DecayParams] reads in animon_core.
class EditableCoefficient {
  const EditableCoefficient({
    required this.id,
    required this.label,
    required this.path,
    required this.min,
    required this.max,
  });

  final String id;
  final String label;
  final String path;
  final double min;
  final double max;
}

/// The editable set for the manifest-editing slice: decay rates and the
/// happiness stimuli from examples/manifests/basic.yaml. Input weights stay
/// read-only until the simulation preview lands; exposing another coefficient
/// only means adding an entry here (the path must resolve inside `decay`).
const List<EditableCoefficient> kEditableCoefficients = [
  EditableCoefficient(
      id: 'hunger_per_hour.base',
      label: 'Hunger rate (base)',
      path: 'hunger_per_hour.base',
      min: 0.0,
      max: 0.2),
  EditableCoefficient(
      id: 'energy_regen_per_hour.base',
      label: 'Energy regen (base)',
      path: 'energy_regen_per_hour.base',
      min: 0.0,
      max: 0.2),
  EditableCoefficient(
      id: 'hygiene_decay_per_hour.base',
      label: 'Hygiene decay (base)',
      path: 'hygiene_decay_per_hour.base',
      min: 0.0,
      max: 0.2),
  EditableCoefficient(
      id: 'health_drain.rate_per_hour_above_thresholds',
      label: 'Health drain rate',
      path: 'health_drain.rate_per_hour_above_thresholds',
      min: 0.0,
      max: 0.2),
  EditableCoefficient(
      id: 'stress_relax_per_hour.base',
      label: 'Stress relax (base)',
      path: 'stress_relax_per_hour.base',
      min: 0.0,
      max: 0.2),
  EditableCoefficient(
      id: 'happiness_drift.toward_neutral_rate',
      label: 'Happiness drift to neutral',
      path: 'happiness_drift.toward_neutral_rate',
      min: 0.0,
      max: 0.05),
  EditableCoefficient(
      id: 'happiness_drift.stimuli.play',
      label: 'Happiness stimulus: play',
      path: 'happiness_drift.stimuli.play',
      min: 0.0,
      max: 0.5),
  EditableCoefficient(
      id: 'happiness_drift.stimuli.petting',
      label: 'Happiness stimulus: petting',
      path: 'happiness_drift.stimuli.petting',
      min: 0.0,
      max: 0.5),
  EditableCoefficient(
      id: 'happiness_drift.stimuli.neglect_penalty',
      label: 'Happiness stimulus: neglect penalty',
      path: 'happiness_drift.stimuli.neglect_penalty',
      min: -0.2,
      max: 0.0),
];

/// Current value of the coefficient at [path], or null when the loaded
/// manifest does not define it (e.g. a non-basic manifest).
double? coefficientValue(Manifest manifest, String path) {
  Object? current = manifest.simulation.decay.raw;
  for (final key in path.split('.')) {
    if (current is! Map<String, Object?> || !current.containsKey(key)) {
      return null;
    }
    current = current[key];
  }
  return current is num ? current.toDouble() : null;
}

/// Returns a copy of [manifest] with `simulation.decay.<path>` set to [value].
/// Throws [FormatException] when the path does not resolve through mappings.
Manifest applyCoefficientEdit(Manifest manifest, String path, double value) {
  final raw = _deepSet(manifest.simulation.decay.raw, path.split('.'), value);
  final simulation = SimulationSpec(
    timestepSeconds: manifest.simulation.timestepSeconds,
    lifespanDays: manifest.simulation.lifespanDays,
    decay: DecaySpec(raw: raw),
    evolution: manifest.simulation.evolution,
    offlineCatchup: manifest.simulation.offlineCatchup,
  );
  return Manifest(
    schemaVersion: manifest.schemaVersion,
    manifestId: manifest.manifestId,
    description: manifest.description,
    genome: manifest.genome,
    inputs: manifest.inputs,
    outputs: manifest.outputs,
    simulation: simulation,
    model: manifest.model,
    dataset: manifest.dataset,
  );
}

Map<String, Object?> _deepSet(
    Map<String, Object?> source, List<String> segments, Object? value) {
  final key = segments.first;
  if (segments.length == 1) return {...source, key: value};
  final child = source[key];
  if (child is! Map<String, Object?>) {
    throw FormatException(
        'simulation.decay.${segments.join('.')}: expected a mapping');
  }
  return {...source, key: _deepSet(child, segments.sublist(1), value)};
}
