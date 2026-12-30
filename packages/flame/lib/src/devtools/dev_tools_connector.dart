import 'dart:convert';
import 'dart:developer';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/debug.dart';
import 'package:flame/game.dart';
import 'package:flame/src/devtools/dev_tools_service.dart';
import 'package:flutter/foundation.dart';

/// Handles a request to a service extension that is about the [game].
typedef GameExtensionHandler = Future<ServiceExtensionResponse> Function(
  FlameGame game,
  Map<String, String> parameters,
);

/// When a [DevToolsConnector] is initialized by the [DevToolsService] it will
/// call the [init] method the first time, where you should register
/// service extensions which makes it possible for the devtools extension to
/// communicate with your interface. Then the [initGame] method will be called
/// every time a new game is set in the service.
abstract class DevToolsConnector() {
  this {
    init();
  }

  /// The game that is observed at the moment.
  ///
  /// A request can be about another game, so the handler of a service
  /// extension that is registered with [registerGameExtension] should use the
  /// game that it is given instead.
  late FlameGame game;

  /// The handlers that were registered with [registerGameExtension], by the
  /// name of their service extension.
  @visibleForTesting
  final gameExtensions = <String, GameExtensionHandler>{};

  /// In this method, you should register service extensions using
  /// [registerGameExtension], or for the ones that aren't about a game using
  /// [registerExtension] from dart:developer
  /// (see https://api.flutter.dev/flutter/dart-developer/registerExtension.html).
  void init();

  /// Registers the service extension [name], which has to start with `ext.`,
  /// for requests that are about a game.
  ///
  /// The [handler] is given the game that is selected by the `game` parameter
  /// of the request, which is an id or a type as described in
  /// [DevToolsService.findGame], or the observed game without that parameter.
  /// The errors that it responds with are prefixed with the name of the game,
  /// so that it is clear which one a request went to.
  ///
  /// The request fails when no game has been created yet, unless there is a
  /// [resultWithoutGame] for a request that doesn't select one.
  @protected
  void registerGameExtension(
    String name,
    GameExtensionHandler handler, {
    Map<String, Object?>? resultWithoutGame,
  }) {
    Future<ServiceExtensionResponse> handle(
      FlameGame game,
      Map<String, String> parameters,
    ) async {
      final response = await handler(game, parameters);
      final errorCode = response.errorCode;
      return errorCode == null
          ? response
          : ServiceExtensionResponse.error(
              errorCode,
              '${DevToolsService.describeGame(game)}: ${response.errorDetail}',
            );
    }

    gameExtensions[name] = handle;
    registerExtension(name, (_, parameters) async {
      final selector = parameters['game'];
      final (:game, :error) = DevToolsService.instance.findGame(selector);
      if (game == null && selector == null && resultWithoutGame != null) {
        return ServiceExtensionResponse.result(json.encode(resultWithoutGame));
      }
      return game == null
          ? ServiceExtensionResponse.error(
              ServiceExtensionResponse.invalidParams,
              error!,
            )
          : await handle(game, parameters);
    });
  }

  @mustCallSuper
  // ignore: use_setters_to_change_properties
  void initGame(FlameGame game) {
    this.game = game;
  }

  /// Here you can do clean-up before a new game is set in the connector.
  void disposeGame() {}

  /// Finds a component by its id in the tree of [game], which is the observed
  /// game by default.
  ///
  /// Returns the component if found, otherwise null.
  T? findComponent<T extends Component>(int? id, {FlameGame? game}) {
    T? component;
    (game ?? this.game).propagateToChildren<T>(
      (c) {
        if (c.hashCode == id) {
          component = c;
          return false;
        }
        return true;
      },
      includeSelf: true,
    );

    return component;
  }

  /// Finds the component with the `ComponentKey` called [name] in the tree of
  /// [game].
  ///
  /// The keys of the components in a game that is a component of [game] are
  /// only registered in that one, so those are searched for in the tree.
  static Component? findComponentByKeyName(FlameGame game, String name) {
    return game.findByKeyName<Component>(name) ??
        game.descendants(includeSelf: true).where((component) {
          final key = component.key;
          return key != null && ComponentKey.nameOf(key) == name;
        }).firstOrNull;
  }

  /// Encodes [image] as a base64 PNG string and disposes the image.
  Future<String> encodePng(Image image) async {
    final byteData = await image.toByteData(format: ImageByteFormat.png);
    image.dispose();
    return base64Encode(byteData!.buffer.asUint8List());
  }
}
