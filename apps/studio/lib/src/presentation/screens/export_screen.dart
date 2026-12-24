// SPDX-License-Identifier: Apache-2.0

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Placeholder dataset export screen.
///
/// TODO: run the ExportDataset use case with the selected format (see
/// docs/dataset_format.md) once simulation rollouts exist; enable the button
/// when a manifest and preview data are loaded.
class ExportScreen extends StatefulWidget {
  const ExportScreen({super.key});

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  String _format = 'CSV';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Animon Studio — Export')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Dataset format'),
            RadioGroup<String>(
              groupValue: _format,
              onChanged: (v) => setState(() => _format = v!),
              child: const Column(
                children: [
                  RadioListTile<String>(title: Text('CSV'), value: 'CSV'),
                  RadioListTile<String>(title: Text('JSONL'), value: 'JSONL'),
                  RadioListTile<String>(title: Text('Binary'), value: 'binary'),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: null, // TODO: enable once export data is available.
              child: const Text('Export dataset'),
            ),
          ],
        ),
      ),
    );
  }
}
