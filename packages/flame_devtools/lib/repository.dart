import 'package:devtools_extensions/devtools_extensions.dart';
import 'package:flame/devtools.dart';
import 'package:flame_devtools/behavior_tree_snapshot.dart';
import 'package:flame_devtools/component_inspector_snapshot.dart';
import 'package:vm_service/vm_service.dart' show RPCError;

abstract final class Repository() {
  /// Whether the extension is connected to a running app.
  static bool get isConnected => serviceManager.connectedState.value.connected;

  static Future<ComponentTreeNode> getComponentTree() async {
    final componentTreeResponse = await serviceManager
        .callServiceExtensionOnMainIsolate(
          'ext.flame_devtools.getComponentTree',
        );
    return ComponentTreeNode.fromJson(
      componentTreeResponse.json!['component_tree'] as Map<String, dynamic>,
    );
  }

  static Future<Overlays> getOverlays() async {
    final overlaysResponse = await serviceManager
        .callServiceExtensionOnMainIsolate(
          'ext.flame_devtools.getOverlays',
        );
    return Overlays.fromJson(overlaysResponse.json!);
  }

  static Future<void> navigateToOverlay(String overlay) async {
    await serviceManager.callServiceExtensionOnMainIsolate(
      'ext.flame_devtools.navigateToOverlay',
      args: {'overlay': overlay},
    );
  }

  static Future<void> setOverlay(
    String overlay, {
    required bool active,
  }) async {
    await serviceManager.callServiceExtensionOnMainIsolate(
      'ext.flame_devtools.setOverlay',
      args: {'overlay': overlay, 'active': active.toString()},
    );
  }

  static Future<String> getComponentLifecycleState({required int id}) async {
    final infoResponse = await serviceManager.callServiceExtensionOnMainIsolate(
      'ext.flame_devtools.getComponentInfo',
      args: {'id': id.toString()},
    );
    return infoResponse.json!['lifecycleState'] as String;
  }

  static Future<bool> swapDebugMode({int? id}) async {
    final nextDebugMode = !(await getDebugMode(id: id));
    await serviceManager.callServiceExtensionOnMainIsolate(
      'ext.flame_devtools.setDebugMode',
      args: {
        'debug_mode': nextDebugMode.toString(),
        if (id != null) 'id': id.toString(),
      },
    );
    return nextDebugMode;
  }

  static Future<bool> getDebugMode({int? id}) async {
    final debugModeResponse = await serviceManager
        .callServiceExtensionOnMainIsolate(
          'ext.flame_devtools.getDebugMode',
          args: {if (id != null) 'id': id.toString()},
        );
    return debugModeResponse.json!['debug_mode'] as bool;
  }

  static Future<bool> setPaused({required bool shouldPause}) async {
    await serviceManager.callServiceExtensionOnMainIsolate(
      'ext.flame_devtools.setPaused',
      args: {'paused': shouldPause.toString()},
    );
    return shouldPause;
  }

  static Future<bool> getPaused() async {
    final getPausedResponse = await serviceManager
        .callServiceExtensionOnMainIsolate(
          'ext.flame_devtools.getPaused',
        );
    return getPausedResponse.json!['paused'] as bool;
  }

  static Future<double> step({required double stepTime}) async {
    final stepResponse = await serviceManager.callServiceExtensionOnMainIsolate(
      'ext.flame_devtools.step',
      args: {'step_time': stepTime.toString()},
    );
    return (stepResponse.json!['step_time'] as num).toDouble();
  }

  /// Gets the behavior tree of the component with the given [id], or null if
  /// the component does not have one.
  ///
  /// The service extension for this is registered by `flame_behavior_tree`, so
  /// it does not exist at all in games that do not use that package. That is
  /// not an error, those games simply have no behavior trees.
  static Future<BehaviorTreeSnapshot?> getBehaviorTree({
    required int id,
  }) async {
    try {
      final response = await serviceManager.callServiceExtensionOnMainIsolate(
        'ext.flame_devtools.getBehaviorTree',
        args: {'id': id.toString()},
      );
      final json = response.json!;
      if (json['hasBehaviorTree'] != true) {
        return null;
      }
      return BehaviorTreeSnapshot.fromJson(json);
    } on Exception {
      return null;
    }
  }

  static Future<String?> snapshot({required int id}) async {
    final snapshotResponse = await serviceManager
        .callServiceExtensionOnMainIsolate(
          'ext.flame_devtools.getComponentSnapshot',
          args: {'id': id.toString()},
        );
    return snapshotResponse.json!['snapshot'] as String?;
  }

  static Future<ImageCacheInfo> getImageCache() async {
    final imageCacheResponse = await serviceManager
        .callServiceExtensionOnMainIsolate(
          'ext.flame_devtools.getImageCache',
        );
    return ImageCacheInfo.fromJson(imageCacheResponse.json!);
  }

  /// Evicts the unused images in the game's image cache and returns the
  /// estimated number of bytes that were freed.
  static Future<int> evictUnusedImages() async {
    final evictResponse = await serviceManager
        .callServiceExtensionOnMainIsolate(
          'ext.flame_devtools.evictUnusedImages',
        );
    return evictResponse.json!['freed_bytes'] as int;
  }

  /// Gets the sections that the inspectors of the game return for the
  /// component with the given [id].
  static Future<List<InspectorSectionSnapshot>> getComponentInspectors({
    required int id,
  }) async {
    final response = await serviceManager.callServiceExtensionOnMainIsolate(
      'ext.flame_devtools.getComponentInspectors',
      args: {'id': id.toString()},
    );
    return [
      for (final section in response.json!['sections'] as List)
        InspectorSectionSnapshot.fromJson(section as Map<String, dynamic>),
    ];
  }

  /// Sets the [property] in the [section] of the component with the given
  /// [id], which is set to null if the [value] is null.
  ///
  /// It throws an [InspectorPropertyException] with the reason if the game
  /// rejects the [value].
  ///
  /// The [section] is one that is built into Flame if [isBuiltIn] is true, and
  /// otherwise one that is registered by the game.
  static Future<void> setComponentInspectorProperty({
    required int id,
    required String section,
    required bool isBuiltIn,
    required String property,
    required String? value,
  }) async {
    try {
      await serviceManager.callServiceExtensionOnMainIsolate(
        'ext.flame_devtools.setComponentInspectorProperty',
        args: {
          'id': id.toString(),
          'section': section,
          'builtIn': isBuiltIn.toString(),
          'property': property,
          if (value == null) 'is_null': 'true' else 'value': value,
        },
      );
    } on RPCError catch (error) {
      throw InspectorPropertyException(error.details ?? error.message);
    }
  }
}

class Overlays({
  required final List<String> registered,
  required final List<String> active,
}) {
  factory Overlays.fromJson(Map<String, dynamic> json) {
    return Overlays(
      registered: List<String>.from(json['overlays'] as List),
      active: List<String>.from(json['active'] as List),
    );
  }
}
