// SPDX-License-Identifier: Apache-2.0

import 'dart:io';

/// Diffs two manifest YAML files and reports semantic changes (gene indices,
/// input/output contract, simulation parameters).
///
/// TODO: implement structured diff with schema_version awareness.
Future<void> main(List<String> args) async {
  stdout.writeln('manifest_diff: not implemented');
  exit(0);
}
