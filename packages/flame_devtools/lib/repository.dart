import 'package:devtools_extensions/devtools_extensions.dart';
import 'package:flame/devtools.dart';
import 'package:flame_devtools/behavior_tree_snapshot.dart';
import 'package:flame_devtools/component_inspector_snapshot.dart';
import 'package:flame_devtools/component_rendering.dart';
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

  static Future<int> getComponentPriority({required int id}) async {
    final infoResponse = await serviceManager.callServiceExtensionOnMainIsolate(
      'ext.flame_devtools.getComponentInfo',
      args: {'id': id.toString()},
    );
    final attributes = infoResponse.json!['attributes'] as Map<String, dynamic>;
    return attributes['priority'] as int;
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

  static Future<PositionComponentAttributes> getPositionComponentAttributes({
    required int id,
  }) async {
    final potentialPositionComponentResponse = await serviceManager
        .callServiceExtensionOnMainIsolate(
          'ext.flame_devtools.getPositionComponentAttributes',
          args: {'id': id.toString()},
        );

    return PositionComponentAttributes.fromJson(
      potentialPositionComponentResponse.json!,
    );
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

  /// Sets the [attribute] of the component with the given [id], where
  /// `priority` can be set on any component and the other attributes only on
  /// position components.
  static Future<void> setComponentAttribute({
    required int id,
    required String attribute,
    required Object value,
  }) async {
    await serviceManager.callServiceExtensionOnMainIsolate(
      'ext.flame_devtools.setPositionComponentAttributes',
      args: {
        'id': id.toString(),
        'attribute': attribute,
        'value': value.toString(),
      },
    );
  }

  /// Gets the text of the text component with the given [id].
  static Future<String> getComponentText({required int id}) async {
    final infoResponse = await serviceManager.callServiceExtensionOnMainIsolate(
      'ext.flame_devtools.getComponentInfo',
      args: {'id': id.toString()},
    );
    final attributes = infoResponse.json!['attributes'] as Map<String, dynamic>;
    final text = attributes['text'];
    if (text is! String) {
      throw StateError('The component with id $id is not a TextComponent.');
    }
    return text;
  }

  /// Sets the text of the text component with the given [id], where an empty
  /// [text] is a valid value.
  static Future<void> setComponentText({
    required int id,
    required String text,
  }) async {
    await serviceManager.callServiceExtensionOnMainIsolate(
      'ext.flame_devtools.setComponentText',
      args: {
        'id': id.toString(),
        'text': text,
      },
    );
  }

  /// Gets whether the component with the given [id] is visible and its
  /// opacity, where each is null if the component doesn't have it.
  static Future<ComponentRendering> getComponentRendering({
    required int id,
  }) async {
    final infoResponse = await serviceManager.callServiceExtensionOnMainIsolate(
      'ext.flame_devtools.getComponentInfo',
      args: {'id': id.toString()},
    );
    return ComponentRendering.fromAttributes(
      infoResponse.json!['attributes'] as Map<String, dynamic>,
    );
  }

  /// Sets the rendering [attribute], `isVisible` or `opacity`, of the
  /// component with the given [id].
  static Future<void> setComponentRendering({
    required int id,
    required String attribute,
    required Object value,
  }) async {
    await serviceManager.callServiceExtensionOnMainIsolate(
      'ext.flame_devtools.setComponentRendering',
      args: {
        'id': id.toString(),
        'attribute': attribute,
        'value': value.toString(),
      },
    );
  }

  /// Gets the sections that the inspectors of the game return for the
  /// component with the given [id].
  ///
  /// It is empty if they can't be read, since the service extension doesn't
  /// exist in games that use an older version of Flame.
  static Future<List<InspectorSectionSnapshot>> getComponentInspectors({
    required int id,
  }) async {
    try {
      final response = await serviceManager.callServiceExtensionOnMainIsolate(
        'ext.flame_devtools.getComponentInspectors',
        args: {'id': id.toString()},
      );
      return [
        for (final section in response.json!['sections'] as List)
          InspectorSectionSnapshot.fromJson(section as Map<String, dynamic>),
      ];
    } on Exception {
      return const [];
    }
  }

  /// Sets the [property] in the [section] of the component with the given
  /// [id], which is set to null if the [value] is null.
  ///
  /// It throws an [InspectorPropertyException] with the reason if the game
  /// rejects the [value].
  static Future<void> setComponentInspectorProperty({
    required int id,
    required String section,
    required String property,
    required String? value,
  }) async {
    try {
      await serviceManager.callServiceExtensionOnMainIsolate(
        'ext.flame_devtools.setComponentInspectorProperty',
        args: {
          'id': id.toString(),
          'section': section,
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

class PositionComponentAttributes({
  required final double x,
  required final double y,
  required final double width,
  required final double height,
  required final double angle,
  required final double scaleX,
  required final double scaleY,
  required final String anchor,
}) {
  factory PositionComponentAttributes.fromJson(Map<String, dynamic> json) {
    return PositionComponentAttributes(
      x: (json['x'] as num).toDouble(),
      y: (json['y'] as num).toDouble(),
      width: (json['width'] as num).toDouble(),
      height: (json['height'] as num).toDouble(),
      angle: (json['angle'] as num).toDouble(),
      scaleX: (json['scaleX'] as num).toDouble(),
      scaleY: (json['scaleY'] as num).toDouble(),
      anchor: json['anchor'] as String,
    );
  }
}
