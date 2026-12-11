import 'package:flame_devtools/material.dart';
import 'package:flame_devtools/providers/component_rendering_provider.dart';
import 'package:flame_devtools/repository.dart';
import 'package:flame_devtools/widgets/rendering_fields.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shows whether a component is visible and its opacity, and changes them in
/// the running game.
class const RenderingForm({
  required final int componentId,
  super.key,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rendering = ref.watch(componentRenderingProvider(componentId));

    return rendering.when(
      error: (e, s) => const Text('Error loading the rendering properties'),
      loading: () => const Center(child: CircularProgressIndicator()),
      data: (rendering) {
        return RenderingFields(
          componentId: componentId,
          rendering: rendering,
          onVisibleChanged: (isVisible) async {
            await Repository.setComponentRendering(
              id: componentId,
              attribute: 'isVisible',
              value: isVisible,
            );
            // Re-read the value so the checkbox shows the visibility that is
            // actually set in the running game.
            if (context.mounted) {
              ref.invalidate(componentRenderingProvider(componentId));
            }
          },
          onOpacityChanged: (opacity) => Repository.setComponentRendering(
            id: componentId,
            attribute: 'opacity',
            value: opacity,
          ),
        );
      },
    );
  }
}
