import 'package:flame_devtools/material.dart';
import 'package:flame_devtools/providers/component_inspectors_provider.dart';
import 'package:flame_devtools/repository.dart';
import 'package:flame_devtools/widgets/inspector_section_fields.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shows the sections that the inspectors of the game return for a component,
/// and changes their properties in the running game.
///
/// It shows nothing if there are none, so it can be added for any component.
class const ComponentInspectors({
  required final int componentId,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sections =
        ref.watch(componentInspectorsProvider(componentId)).value ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        for (final section in sections)
          InspectorSectionFields(
            componentId: componentId,
            section: section,
            onChanged: (property, value) async {
              try {
                await Repository.setComponentInspectorProperty(
                  id: componentId,
                  section: section.title,
                  property: property,
                  value: value,
                );
              } finally {
                // Re-read the values, since the setter can change the value
                // that it is given, or other properties. This waits for them
                // so that the field can show the value that was actually set.
                if (context.mounted) {
                  ref.invalidate(componentInspectorsProvider(componentId));
                  await ref.read(
                    componentInspectorsProvider(componentId).future,
                  );
                }
              }
            },
          ),
      ],
    );
  }
}
