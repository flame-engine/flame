import 'package:flame_devtools/component_inspector_snapshot.dart';
import 'package:flame_devtools/repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final componentInspectorsProvider = FutureProvider.autoDispose
    .family<List<InspectorSectionSnapshot>, int>(
      (ref, id) async {
        return await Repository.getComponentInspectors(id: id);
      },
    );
