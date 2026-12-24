// SPDX-License-Identifier: Apache-2.0

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Slider for one manifest weight or simulation coefficient.
class WeightSlider extends StatelessWidget {
  const WeightSlider({
    super.key,
    required this.label,
    this.value = 0.5,
    this.min = 0.0,
    this.max = 1.0,
    this.enabled = false,
    this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final bool enabled;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    final slider = Slider(
      value: value.clamp(min, max),
      min: min,
      max: max,
      onChanged: enabled ? (v) => onChanged?.call(v) : null,
    );
    if (enabled) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(label), slider],
      );
    }
    // Input weights stay read-only until the simulation preview exists.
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
