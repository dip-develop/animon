// SPDX-License-Identifier: Apache-2.0

/// Deterministic xorshift32 PRNG (Marsaglia, 2003) used by simulation
/// rollouts and golden-vector generation.
///
/// The C firmware mirrors this exact algorithm, seed handling and masking so
/// that golden vectors replay identically on-device; any change here must be
/// mirrored in firmware and the vectors regenerated. State is kept as an
/// unsigned 32-bit value via masking (Dart ints are 64-bit).
class Rng {
  /// Seeds the generator. Seed 0 is remapped to 1 because xorshift32 has a
  /// fixed point at 0 and would otherwise produce an all-zero stream.
  Rng(int seed) : _state = seed == 0 ? 1 : seed & 0xFFFFFFFF;

  int _state;

  /// Next pseudorandom uint32: x ^= x << 13; x ^= x >> 17; x ^= x << 5.
  int nextUint32() {
    var x = _state;
    x = (x ^ ((x << 13) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    x ^= x >> 17;
    x = (x ^ ((x << 5) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    _state = x;
    return x;
  }

  /// Uniform double in [0, 1).
  double nextDouble() => nextUint32() / 4294967296.0;

  /// Uniform int in [0, max). Returns 0 when max <= 0.
  int nextInt(int max) => max <= 0 ? 0 : (nextDouble() * max).floor();
}
