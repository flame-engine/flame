import 'package:flame_devtools/material.dart';
import 'package:flame_devtools/providers/component_priority_provider.dart';
import 'package:flame_devtools/repository.dart';
import 'package:flame_devtools/widgets/incremental_number_form_field.dart';
import 'package:flame_devtools/widgets/property_descriptions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class const ComponentPriorityForm({
  required final int componentId,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final priority = ref.watch(componentPriorityProvider(componentId));

    return priority.when(
      error: (e, s) => const Text('Error loading the component priority'),
      loading: () => const Center(child: CircularProgressIndicator()),
      data: (priority) {
        return IncrementalNumberFormField<int>(
          key: Key('priority_field_$componentId'),
          label: 'Priority',
          tooltip: PropertyDescriptions.priority,
          initialValue: priority,
          onChanged: (v) => Repository.setComponentAttribute(
            id: componentId,
            attribute: 'priority',
            value: v,
          ),
        );
      },
    );
  }
}
