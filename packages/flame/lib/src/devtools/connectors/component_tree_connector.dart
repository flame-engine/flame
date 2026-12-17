import 'dart:convert';
import 'dart:developer';

import 'package:flame/components.dart';
import 'package:flame/src/devtools/component_attributes.dart';
import 'package:flame/src/devtools/dev_tools_connector.dart';

/// The [ComponentTreeConnector] is responsible for reporting the component
/// tree of the game, and information about single components, to the devtools
/// extension.
class ComponentTreeConnector() extends DevToolsConnector {
  @override
  void init() {
    // Get the component tree of the game.
    registerExtension(
      'ext.flame_devtools.getComponentTree',
      (method, parameters) async {
        final componentTree = ComponentTreeNode.fromComponent(game);

        return ServiceExtensionResponse.result(
          json.encode({
            'component_tree': componentTree.toJson(),
          }),
        );
      },
    );

    // Get information about a single component in the tree.
    registerExtension(
      'ext.flame_devtools.getComponentInfo',
      (method, parameters) async {
        final id = int.tryParse(parameters['id'] ?? '');
        final component = findComponent<Component>(id);
        if (component == null) {
          return ServiceExtensionResponse.error(
            ServiceExtensionResponse.invalidParams,
            'No component with the id ${parameters['id']} was found.',
          );
        }

        return ServiceExtensionResponse.result(
          json.encode({
            'id': id,
            'name': component.runtimeType.toString(),
            'toString': component.toString(),
            'parent': component.parent?.hashCode,
            'childCount': component.children.length,
            'debugMode': component.debugMode,
            'lifecycleState': lifecycleState(component),
            'attributes': componentAttributes(component),
          }),
        );
      },
    );
  }
}

/// Returns a human readable description of where [component] is in its
/// lifecycle, reported to the devtools extension.
String lifecycleState(Component component) {
  if (component.isRemoving) {
    return 'Removing';
  }
  if (component.isMounted) {
    return 'Mounted';
  }
  if (component.isLoaded) {
    return 'Loaded';
  }
  return component.isLoading ? 'Loading' : 'Detached';
}

/// The component types that the devtools extension shows extra fields for,
/// listed in the `types` of a [ComponentTreeNode].
enum DevToolsComponentType() {
  /// A [TextComponent], whose text can be edited.
  text,
}

final _typesByName = DevToolsComponentType.values.asNameMap();

/// This should only be used internally by the devtools extension.
class ComponentTreeNode(
  final int id,
  final String name,
  final String toStringText,
  final List<ComponentTreeNode> children, {
  required final bool isPositionComponent,
  final Map<String, dynamic> attributes = const {},
  final Set<DevToolsComponentType> types = const {},
}) {
  ComponentTreeNode.fromComponent(Component component)
    : this(
        component.hashCode,
        component.runtimeType.toString(),
        component.toString(),
        component.children.map(ComponentTreeNode.fromComponent).toList(),
        isPositionComponent: component is PositionComponent,
        attributes: componentAttributes(component),
        types: {
          if (component is TextComponent) DevToolsComponentType.text,
        },
      );

  ComponentTreeNode.fromJson(Map<String, dynamic> json)
    : this(
        json['id'] as int,
        json['name'] as String,
        json['toString'] as String,
        (json['children'] as List)
            .map((e) => ComponentTreeNode.fromJson(e as Map<String, dynamic>))
            .toList(),
        isPositionComponent: json['isPositionComponent'] as bool,
        attributes: (json['attributes'] as Map<String, dynamic>?) ?? const {},
        // Types that a newer version of Flame added are skipped.
        types: {
          for (final type in (json['types'] as List?) ?? const [])
            ?_typesByName[type as String],
        },
      );

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'toString': toStringText,
      'isPositionComponent': isPositionComponent,
      'types': [for (final type in types) type.name],
      'attributes': attributes,
      'children': children.map((e) => e.toJson()).toList(),
    };
  }
}
