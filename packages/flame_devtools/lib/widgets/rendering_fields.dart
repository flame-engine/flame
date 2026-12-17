import 'dart:async';

import 'package:flame_devtools/component_rendering.dart';
import 'package:flame_devtools/material.dart';
import 'package:flame_devtools/widgets/incremental_number_form_field.dart';
import 'package:flame_devtools/widgets/property_descriptions.dart';
import 'package:flame_devtools/widgets/property_tooltip.dart';

/// The "Rendering" section of a component, with a checkbox for whether it is
/// visible and a field for its opacity, each only shown when the component
/// has it.
class const RenderingFields({
  required final int componentId,
  required final ComponentRendering rendering,
  required final ValueChanged<bool> onVisibleChanged,
  required final FutureOr<void> Function(double) onOpacityChanged,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isVisible = rendering.isVisible;
    final opacity = rendering.opacity;
    if (isVisible == null && opacity == null) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Rendering', style: theme.textTheme.labelLarge),
        if (isVisible != null)
          PropertyTooltip(
            message: PropertyDescriptions.isVisible,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Checkbox(
                  key: Key('visible_checkbox_$componentId'),
                  value: isVisible,
                  onChanged: (value) => onVisibleChanged(value ?? false),
                ),
                Text('Visible', style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        if (opacity != null)
          IncrementalNumberFormField<double>(
            key: Key('opacity_field_$componentId'),
            label: 'Opacity',
            tooltip: PropertyDescriptions.opacity,
            // The paint stores its alpha as one of 256 steps, so 0.25 comes
            // back as 0.2509803921568627, which is shown as 0.25.
            initialValue: double.parse(opacity.toStringAsFixed(2)),
            scrubStep: 0.01,
            min: 0,
            max: 1,
            onChanged: onOpacityChanged,
          ),
      ],
    );
  }
}
