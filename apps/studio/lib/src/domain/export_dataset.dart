// SPDX-License-Identifier: Apache-2.0

/// Exports a dataset (JSONL/CSV/binary) for training.
abstract class ExportDataset {
  /// TODO: serialize simulation rollouts to the requested format per
  /// docs/dataset_format.md and write them under the target directory.
  Future<int> call({required String outputPath, required String format});
}
