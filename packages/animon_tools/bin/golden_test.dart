// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

/// Generates and replays golden test vectors (examples/test_vectors/) so the
/// Dart simulation and the C firmware stay numerically in sync.
///
/// TODO: implement vector generation from animon_core rollouts and replay
/// comparison per the protocol in ARCHITECTURE.md.
Future<void> main(List<String> args) async {
  stdout.writeln('golden_test: not implemented');
  exit(0);
}
