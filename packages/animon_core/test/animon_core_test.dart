// SPDX-License-Identifier: Apache-2.0

import 'package:test/test.dart';
import 'package:animon_core/animon_core.dart';

void main() {
  test('library imports cleanly', () {
    expect(Manifest, isNotNull);
    expect(Genome, isNotNull);
    expect(PetState, isNotNull);
    expect(Simulator, isNotNull);
    expect(DatasetRow, isNotNull);
    expect(Rng, isNotNull);
  });
}
