// SPDX-License-Identifier: Apache-2.0

/// Runtime state of a living Animon instance. Immutable value object; every
/// mutation goes through [copyWith], which re-applies the clamping
/// invariants: normalized parameters stay within [0, 1], [circadianOffset]
/// within [-1, 1], and [ageDays] is non-negative.
class PetState {
  const PetState({
    required this.genome,
    required this.ageDays,
    this.hunger = 0.5,
    this.energy = 0.8,
    this.health = 1.0,
    this.hygiene = 0.8,
    this.happiness = 0.5,
    this.stress = 0.2,
    this.discipline = 0.5,
    this.trust = 0.5,
    this.timeSinceInteraction = 0.0,
    this.circadianOffset = 0.0,
  });

  /// Fixed-at-birth genes (manifest genome indices 0-5), each in [0, 1].
  final List<double> genome;

  /// Raw age in days; the model input is ageDays / lifespan_days clamped.
  final double ageDays;

  final double hunger;
  final double energy;
  final double health;
  final double hygiene;
  final double happiness;
  final double stress;
  final double discipline;
  final double trust;

  /// Normalized time since the last interaction event, in [0, 1]. The
  /// simulator advances it by deltaHours / full_scale_hours from the
  /// manifest's linear normalization of `time_since_interaction`.
  final double timeSinceInteraction;

  /// Sinusoid-normalized circadian phase, range [-1, 1].
  final double circadianOffset;

  PetState copyWith({
    List<double>? genome,
    double? ageDays,
    double? hunger,
    double? energy,
    double? health,
    double? hygiene,
    double? happiness,
    double? stress,
    double? discipline,
    double? trust,
    double? timeSinceInteraction,
    double? circadianOffset,
  }) {
    return PetState(
      genome: genome ?? this.genome,
      ageDays: ageDays != null && ageDays < 0 ? 0 : (ageDays ?? this.ageDays),
      hunger: _unit(hunger ?? this.hunger),
      energy: _unit(energy ?? this.energy),
      health: _unit(health ?? this.health),
      hygiene: _unit(hygiene ?? this.hygiene),
      happiness: _unit(happiness ?? this.happiness),
      stress: _unit(stress ?? this.stress),
      discipline: _unit(discipline ?? this.discipline),
      trust: _unit(trust ?? this.trust),
      timeSinceInteraction:
          _unit(timeSinceInteraction ?? this.timeSinceInteraction),
      circadianOffset: _clamp(circadianOffset ?? this.circadianOffset, -1, 1),
    );
  }

  /// The 17 normalized model inputs in manifest index order. [lifespanDays]
  /// (manifest simulation.lifespan_days) normalizes age at input index 6;
  /// every other field is already stored normalized.
  List<double> toInputVector(int lifespanDays) => [
        ...genome,
        _unit(ageDays / lifespanDays),
        hunger,
        energy,
        health,
        hygiene,
        happiness,
        stress,
        discipline,
        trust,
        timeSinceInteraction,
        circadianOffset,
      ];

  static double _unit(double v) => _clamp(v, 0, 1);

  static double _clamp(double v, double lo, double hi) =>
      v < lo ? lo : (v > hi ? hi : v);

  @override
  bool operator ==(Object other) =>
      other is PetState &&
      ageDays == other.ageDays &&
      hunger == other.hunger &&
      energy == other.energy &&
      health == other.health &&
      hygiene == other.hygiene &&
      happiness == other.happiness &&
      stress == other.stress &&
      discipline == other.discipline &&
      trust == other.trust &&
      timeSinceInteraction == other.timeSinceInteraction &&
      circadianOffset == other.circadianOffset &&
      _listEq(genome, other.genome);

  @override
  int get hashCode => Object.hash(
        ageDays,
        hunger,
        energy,
        health,
        hygiene,
        happiness,
        stress,
        discipline,
        trust,
        timeSinceInteraction,
        circadianOffset,
        Object.hashAll(genome),
      );

  static bool _listEq(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
