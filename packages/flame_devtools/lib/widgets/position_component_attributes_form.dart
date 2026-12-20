import 'package:flame_devtools/material.dart';
import 'package:flame_devtools/providers/position_component_attributes_provider.dart';
import 'package:flame_devtools/repository.dart';
import 'package:flame_devtools/widgets/anchor_picker.dart';
import 'package:flame_devtools/widgets/angle_form_field.dart';
import 'package:flame_devtools/widgets/incremental_number_form_field.dart';
import 'package:flame_devtools/widgets/property_descriptions.dart';
import 'package:flame_devtools/widgets/property_tooltip.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class const PositionComponentAttributesForm({
  required final int componentId,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attributesData = ref.watch(
      positionComponentAttributesProvider(
        componentId,
      ),
    );

    return attributesData.when(
      error: (e, s) => const Text(
        'Error loading component attributes',
      ),
      loading: () => const Center(child: CircularProgressIndicator()),
      data: (attributes) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Position',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            Row(
              children: [
                IncrementalNumberFormField<double>(
                  key: Key('x_field_$componentId'),
                  label: 'X',
                  tooltip: PropertyDescriptions.positionX,
                  initialValue: attributes.x,
                  scrubStep: 1,
                  onChanged: (v) => Repository.setComponentAttribute(
                    id: componentId,
                    attribute: 'x',
                    value: v,
                  ),
                ),
                const SizedBox(width: 8),
                IncrementalNumberFormField<double>(
                  key: Key('y_field_$componentId'),
                  label: 'Y',
                  tooltip: PropertyDescriptions.positionY,
                  initialValue: attributes.y,
                  scrubStep: 1,
                  onChanged: (v) => Repository.setComponentAttribute(
                    id: componentId,
                    attribute: 'y',
                    value: v,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Size',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            Row(
              children: [
                IncrementalNumberFormField<double>(
                  key: Key('width_field_$componentId'),
                  label: 'Width',
                  tooltip: PropertyDescriptions.width,
                  initialValue: attributes.width,
                  scrubStep: 1,
                  onChanged: (v) => Repository.setComponentAttribute(
                    id: componentId,
                    attribute: 'width',
                    value: v,
                  ),
                ),
                const SizedBox(width: 8),
                IncrementalNumberFormField<double>(
                  key: Key('height_field_$componentId'),
                  label: 'Height',
                  tooltip: PropertyDescriptions.height,
                  initialValue: attributes.height,
                  scrubStep: 1,
                  onChanged: (v) => Repository.setComponentAttribute(
                    id: componentId,
                    attribute: 'height',
                    value: v,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Angle',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            AngleFormField(
              key: Key('angle_field_$componentId'),
              radians: attributes.angle,
              onChanged: (v) => Repository.setComponentAttribute(
                id: componentId,
                attribute: 'angle',
                value: v,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Scale',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            Row(
              children: [
                IncrementalNumberFormField<double>(
                  key: Key('scale_x_field_$componentId'),
                  label: 'X',
                  tooltip: PropertyDescriptions.scaleX,
                  initialValue: attributes.scaleX,
                  scrubStep: 0.01,
                  onChanged: (v) => Repository.setComponentAttribute(
                    id: componentId,
                    attribute: 'scaleX',
                    value: v,
                  ),
                ),
                const SizedBox(width: 8),
                IncrementalNumberFormField<double>(
                  key: Key('scale_y_field_$componentId'),
                  label: 'Y',
                  tooltip: PropertyDescriptions.scaleY,
                  initialValue: attributes.scaleY,
                  scrubStep: 0.01,
                  onChanged: (v) => Repository.setComponentAttribute(
                    id: componentId,
                    attribute: 'scaleY',
                    value: v,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            PropertyTooltip(
              message: PropertyDescriptions.anchor,
              child: Text(
                'Anchor',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            AnchorPicker(
              key: Key('anchor_picker_$componentId'),
              anchor: attributes.anchor,
              onSelected: (anchor) async {
                await Repository.setComponentAttribute(
                  id: componentId,
                  attribute: 'anchor',
                  value: anchor,
                );
                // Re-read the attributes so the picker shows the anchor
                // that is actually set in the running game.
                if (context.mounted) {
                  ref.invalidate(
                    positionComponentAttributesProvider(componentId),
                  );
                }
              },
            ),
          ],
        );
      },
    );
  }
}
