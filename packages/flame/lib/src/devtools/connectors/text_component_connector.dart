import 'dart:convert';
import 'dart:developer';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame/src/devtools/dev_tools_connector.dart';
import 'package:meta/meta.dart';

/// The [TextComponentConnector] is responsible for changing the text of a
/// [TextComponent] from the devtools extension.
///
/// The text itself is reported with the other attributes of a component.
class TextComponentConnector() extends DevToolsConnector {
  @override
  void init() {
    registerGameExtension(
      'ext.flame_devtools.setComponentText',
      (game, parameters) => setText(parameters, game),
    );
  }

  /// Changes the text of [component], and completes when it is ready to be
  /// rendered with it.
  ///
  /// A running game redraws the cached image of a text box in its next update,
  /// but a paused game doesn't update, so it is redrawn here then.
  static Future<void> changeText(TextComponent component, String text) async {
    component.text = text;
    if (component is TextBoxComponent &&
        (component.findGame()?.isPaused ?? false)) {
      await component.redraw();
    }
  }

  /// Sets the text of the [TextComponent] with the `id` in [parameters] to the
  /// `text` parameter, which can be empty but not missing.
  @visibleForTesting
  Future<ServiceExtensionResponse> setText(
    Map<String, String> parameters, [
    FlameGame? target,
  ]) async {
    final game = target ?? this.game;
    final id = int.tryParse(parameters['id'] ?? '');
    final component = findComponent<TextComponent>(id, game: game);
    if (component == null) {
      return ServiceExtensionResponse.error(
        ServiceExtensionResponse.invalidParams,
        'No TextComponent found with id: $id',
      );
    }

    final text = parameters['text'];
    if (text == null) {
      return ServiceExtensionResponse.error(
        ServiceExtensionResponse.invalidParams,
        'The text parameter is required.',
      );
    }

    await changeText(component, text);
    // A paused game doesn't repaint by itself, so it is repainted here to
    // show the change.
    if (game.isPaused && game.isAttached) {
      game.renderBox.markNeedsPaint();
    }
    return ServiceExtensionResponse.result(
      json.encode({
        'id': id,
        'text': text,
      }),
    );
  }
}
