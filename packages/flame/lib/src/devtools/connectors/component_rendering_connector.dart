import 'dart:convert';
import 'dart:developer';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame/src/devtools/dev_tools_connector.dart';
import 'package:meta/meta.dart';

/// The [ComponentRenderingConnector] is responsible for changing how a
/// component is rendered from the devtools extension: whether a component
/// with [HasVisibility] is visible, and the opacity of a component with
/// [HasPaint].
///
/// The current values are reported with the other attributes of a component.
class ComponentRenderingConnector() extends DevToolsConnector {
  @override
  void init() {
    registerGameExtension(
      'ext.flame_devtools.setComponentRendering',
      (game, parameters) => setRendering(parameters, game),
    );
  }

  /// Sets the `attribute` in [parameters], either `isVisible` or `opacity`, of
  /// the component with the `id` to the `value`.
  ///
  /// The `value` of `isVisible` is `true` or `false`, and the `value` of
  /// `opacity` is a number from 0 to 1.
  @visibleForTesting
  Future<ServiceExtensionResponse> setRendering(
    Map<String, String> parameters, [
    FlameGame? target,
  ]) async {
    final game = target ?? this.game;
    final id = int.tryParse(parameters['id'] ?? '');
    final attribute = parameters['attribute'];
    final value = parameters['value'] ?? '';

    final component = findComponent<Component>(id, game: game);
    if (component == null) {
      return _invalidParams('No component found with id: $id');
    }

    switch (attribute) {
      case 'isVisible':
        if (component is! HasVisibility) {
          return _invalidParams(
            'The component with id $id does not have HasVisibility.',
          );
        }
        final isVisible = bool.tryParse(value);
        if (isVisible == null) {
          return _invalidParams(
            'Invalid value for isVisible, expected true or false: $value',
          );
        }
        component.isVisible = isVisible;
      case 'opacity':
        if (component is! HasPaint) {
          return _invalidParams(
            'The component with id $id does not have HasPaint.',
          );
        }
        final opacity = double.tryParse(value);
        // Written so that NaN is rejected too.
        if (opacity == null || !(opacity >= 0 && opacity <= 1)) {
          return _invalidParams(
            'Invalid value for opacity, expected a number from 0 to 1: $value',
          );
        }
        component.opacity = opacity;
      default:
        return _invalidParams('Invalid attribute: $attribute');
    }

    // A paused game doesn't repaint by itself, so it is repainted here to
    // show the change.
    if (game.isPaused && game.isAttached) {
      game.renderBox.markNeedsPaint();
    }
    return ServiceExtensionResponse.result(
      json.encode({
        'id': id,
        'attribute': attribute,
        'value': value,
      }),
    );
  }

  ServiceExtensionResponse _invalidParams(String detail) {
    return ServiceExtensionResponse.error(
      ServiceExtensionResponse.invalidParams,
      detail,
    );
  }
}
