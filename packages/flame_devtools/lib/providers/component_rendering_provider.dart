import 'package:flame_devtools/component_rendering.dart';
import 'package:flame_devtools/repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final componentRenderingProvider = FutureProvider.autoDispose
    .family<ComponentRendering, int>(
      (ref, id) async {
        return await Repository.getComponentRendering(id: id);
      },
    );
