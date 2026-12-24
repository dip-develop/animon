// SPDX-License-Identifier: Apache-2.0

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Slider for one manifest input weight.
class WeightSlider extends StatelessWidget {
  const WeightSlider({
    super.key,
    required this.label,
    this.value = 0.5,
    this.enabled = false,
    this.onChanged,
  });

  final String label;
  final double value;
  final bool enabled;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    // TODO: bind to ManifestBloc EditWeightChanged events once editing lands.
    final slider = Slider(
      value: value.clamp(0.0, 1.0),
      onChanged: enabled ? (v) => onChanged?.call(v) : null,
    );
    if (enabled) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(label), slider],
      );
    }
    return Tooltip(
      message: 'coming soon',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: Theme.of(context).disabledColor)),
          Opacity(opacity: 0.4, child: IgnorePointer(child: slider)),
        ],
      ),
    );
  }
}
