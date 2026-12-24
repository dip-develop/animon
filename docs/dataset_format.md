# Dataset format

Datasets are **JSONL** (one JSON object per line), validated by
`schemas/dataset.schema.json`.

## Row layout

Columns follow `inputs.index + outputs.index` order: 17 input columns
(`x0`…`x16`) and 9 output columns (`y0`…`y8`), all floats. Inputs are stored
**normalized** to their declared range; the manifest's normalization block
defines how raw values map to `[range_min, range_max]`.

```json
{"x0": 0.42, "...": "...", "x16": -0.31, "y0": 0.05, "...": "...", "y8": 0.7}
```

## Rules

- Minimum `min_samples` rows (see manifest `dataset.min_samples`).
- Train/val split per manifest `dataset.train_val_split`.
- Rows are produced by studio interaction logs and simulation rollouts;
  both must emit identical column order.
- Lint with `dart run animon_tools:dataset_lint <file.jsonl>`.

Sample rows: `examples/datasets/tiny_sample.jsonl`.