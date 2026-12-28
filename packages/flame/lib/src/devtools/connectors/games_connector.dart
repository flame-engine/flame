import 'dart:convert';
import 'dart:developer';

import 'package:flame/src/devtools/dev_tools_connector.dart';
import 'package:flame/src/devtools/dev_tools_service.dart';

/// The [GamesConnector] is responsible for listing the games that the other
/// service extensions can be used with, by passing the id or the type of one
/// of them as the `game` parameter.
class GamesConnector() extends DevToolsConnector {
  @override
  void init() {
    // Get the games of the app. The `current` one is the game that a request
    // with the same `game` parameter goes to.
    registerGameExtension(
      'ext.flame_devtools.getGames',
      (game, parameters) async {
        return ServiceExtensionResponse.result(
          json.encode({
            'games': [
              for (final other in DevToolsService.instance.games)
                {
                  'id': other.hashCode,
                  'type': other.runtimeType.toString(),
                  'size': other.hasLayout
                      ? [other.canvasSize.x, other.canvasSize.y]
                      : null,
                  'attached': other.isAttached,
                  'current': identical(other, game),
                },
            ],
          }),
        );
      },
      resultWithoutGame: const {'games': <Object>[]},
    );
  }
}
