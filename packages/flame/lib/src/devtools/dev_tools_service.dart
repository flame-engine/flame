import 'dart:async';

import 'package:flame/game.dart';
import 'package:flame/src/devtools/component_inspector.dart';
import 'package:flame/src/devtools/connectors/camera_connector.dart';
import 'package:flame/src/devtools/connectors/component_count_connector.dart';
import 'package:flame/src/devtools/connectors/component_inspector_connector.dart';
import 'package:flame/src/devtools/connectors/component_rendering_connector.dart';
import 'package:flame/src/devtools/connectors/component_snapshot_connector.dart';
import 'package:flame/src/devtools/connectors/component_tree_connector.dart';
import 'package:flame/src/devtools/connectors/debug_mode_connector.dart';
import 'package:flame/src/devtools/connectors/game_loop_connector.dart';
import 'package:flame/src/devtools/connectors/game_snapshot_connector.dart';
import 'package:flame/src/devtools/connectors/games_connector.dart';
import 'package:flame/src/devtools/connectors/hot_reload_connector.dart';
import 'package:flame/src/devtools/connectors/image_cache_connector.dart';
import 'package:flame/src/devtools/connectors/input_connector.dart';
import 'package:flame/src/devtools/connectors/overlay_navigation_connector.dart';
import 'package:flame/src/devtools/connectors/position_component_attributes_connector.dart';
import 'package:flame/src/devtools/connectors/text_component_connector.dart';
import 'package:flame/src/devtools/connectors/widget_connector.dart';
import 'package:flame/src/devtools/dev_tools_connector.dart';
import 'package:meta/meta.dart';

/// When [DevToolsService] is initialized by the [FlameGame] it will call
/// the `init` method for all [DevToolsConnector]s so that they can register
/// service extensions which are the ones that makes it possible for the
/// devtools extension to communicate with the game.
///
/// If there are multiple games in the app, the one that was attached to a
/// `GameWidget` last is observed, and when it is removed from the widget tree
/// the service falls back to the last one that is still attached. A game that
/// is created while the observed game is attached isn't observed until it is
/// attached itself. To observe another game, call
/// [DevToolsService.initWithGame] with it, which lasts until the next game is
/// attached.
class DevToolsService._() {
  static final instance = DevToolsService._();

  /// Initializes the service with the given game instance.
  factory DevToolsService.initWithGame(FlameGame game) {
    instance.initGame(game);
    return instance;
  }

  FlameGame? _game;
  FlameGame get game => _game!;

  /// The games that are attached to a `GameWidget`, in the order that they
  /// were attached.
  final _attachedGames = <FlameGame>[];

  /// The games that requests can be about: all the attached games, and the
  /// observed [game], which is not attached if it was only created or if it was
  /// the last one that was removed from the widget tree.
  List<FlameGame> get games {
    final game = _game;
    return [
      ..._attachedGames,
      if (game != null && !_attachedGames.contains(game)) game,
    ];
  }

  /// Finds the one of the [games] that has the [selector] as its id, which is
  /// its `hashCode`, or as its type, where the type arguments can be left out.
  ///
  /// Without a [selector] this is the observed [game]. Returns an error message
  /// instead if there is not exactly one such game, which is [noGameMessage]
  /// as long as there are no games at all.
  ({FlameGame? game, String? error}) findGame(String? selector) {
    if (selector == null) {
      return _game == null
          ? (game: null, error: noGameMessage)
          : (game: _game, error: null);
    }

    if (games.isEmpty) {
      return (game: null, error: noGameMessage);
    }
    final matches = games.where((game) {
      final type = game.runtimeType.toString();
      return selector == '${game.hashCode}' ||
          selector == type ||
          selector == type.split('<').first;
    }).toList();
    if (matches.length == 1) {
      return (game: matches.single, error: null);
    }
    return (
      game: null,
      error: matches.isEmpty
          ? 'No game with the id or type $selector was found, the games are '
                '${games.map(describeGame).join(', ')}.'
          : 'Several games have the type $selector, use the id of one of them: '
                '${matches.map(describeGame).join(', ')}.',
    );
  }

  /// The error for a request about a game while there is none.
  @internal
  static const noGameMessage = 'No FlameGame has been created yet.';

  /// The type and the id of [game], for messages.
  @internal
  static String describeGame(FlameGame game) {
    return '${game.runtimeType} (id: ${game.hashCode})';
  }

  /// Called when [game] is created, which makes it the observed game unless
  /// that one is attached.
  @internal
  void onGameCreated(FlameGame game) {
    if (!(_game?.isAttached ?? false)) {
      initGame(game);
    }
  }

  /// Called when [game] is attached to a `GameWidget`, which makes it the
  /// observed game.
  @internal
  void onGameAttached(FlameGame game) {
    // The game is still in the list if it was only detached for a moment,
    // because its widget was rebuilt or moved.
    if (!_attachedGames.contains(game)) {
      _attachedGames.add(game);
      initGame(game);
    }
  }

  /// Called when a game is detached from its `GameWidget`.
  ///
  /// Whether it was removed is only known once the current frame is done, since
  /// a game is also detached and attached again when its widget is rebuilt or
  /// moved.
  @internal
  void onGameDetached() {
    scheduleMicrotask(() {
      _attachedGames.removeWhere((game) => !game.isAttached);
      if (!(_game?.isAttached ?? false) && _attachedGames.isNotEmpty) {
        initGame(_attachedGames.last);
      }
    });
  }

  final _inspectorConnector = ComponentInspectorConnector();

  /// The list of available connectors.
  ///
  /// The connectors of Flame are in this list from the start. A connector from
  /// another package, which should be available after the game was created,
  /// is added with [registerConnector].
  late final connectors = <DevToolsConnector>[
    GamesConnector(),
    DebugModeConnector(),
    ComponentCountConnector(),
    ComponentTreeConnector(),
    GameLoopConnector(),
    ComponentSnapshotConnector(),
    GameSnapshotConnector(),
    PositionComponentAttributesConnector(),
    TextComponentConnector(),
    ComponentRenderingConnector(),
    _inspectorConnector,
    OverlayNavigationConnector(),
    InputConnector(),
    CameraConnector(),
    ImageCacheConnector(),
    HotReloadConnector(),
    WidgetConnector(),
  ];

  /// Registers the service extensions of the [connectors], unless that is
  /// already done, and returns whether the app shows its widgets or has a game.
  ///
  /// This happens on its own when the first [FlameGame] is created. The Flame
  /// CLI calls this in an app that has no game yet, for example on its login
  /// screen, to be able to use the widgets of the app. Where the CLI can't do
  /// that, it can be called in `main` instead:
  ///
  /// ```dart
  /// if (kDebugMode) {
  ///   DevToolsService.instance.ensureExtensions();
  /// }
  /// ```
  bool ensureExtensions() {
    // The connectors register their extensions when they are created.
    return connectors.isNotEmpty &&
        (WidgetConnector.isAppShown || games.isNotEmpty);
  }

  /// Adds [connector] to the [connectors], so that it is told about the game
  /// that is observed now and about the games that are set later.
  ///
  /// This is how a package that is built on top of Flame can expose its own
  /// information to the devtools extension. The service extensions of the
  /// connector are registered when it is created, which has to happen only
  /// once, so create it inside a guard.
  void registerConnector(DevToolsConnector connector) {
    connectors.add(connector);
    final game = _game;
    if (game != null) {
      connector.initGame(game);
    }
  }

  /// Adds [inspector], so that the devtools extension shows the section that
  /// it returns for the selected component.
  ///
  /// The sections are shown below the ones that are built into Flame, in the
  /// order that their inspectors were registered. An inspector is only called
  /// while the devtools are used, and it is called often, so it should be fast
  /// and not have side effects.
  ///
  /// ```dart
  /// DevToolsService.instance.registerInspector((component) {
  ///   if (component is! Player) {
  ///     return null;
  ///   }
  ///   return InspectorSection(
  ///     title: 'Player',
  ///     properties: [
  ///       DoubleProperty(
  ///         'speed',
  ///         get: () => component.speed,
  ///         set: (value) => component.speed = value,
  ///         min: 0,
  ///       ),
  ///       // Without a setter the property is read-only.
  ///       IntProperty('health', get: () => component.health),
  ///     ],
  ///   );
  /// });
  /// ```
  ///
  /// Register an inspector only once, for example in `main`, since every
  /// function that is registered adds its own section. Registering the same
  /// function again has no effect.
  void registerInspector(ComponentInspector inspector) {
    _inspectorConnector.inspectors.add(inspector);
  }

  /// Removes an [inspector] that was added with [registerInspector].
  void unregisterInspector(ComponentInspector inspector) {
    _inspectorConnector.inspectors.remove(inspector);
  }

  /// This method is called every time a new game is set in the service and it
  /// is responsible for calling the [DevToolsConnector.initGame] method in all
  /// the connectors. It is also responsible for calling
  /// [DevToolsConnector.disposeGame] of all connectors when a new game is set,
  /// if there was a game set previously.
  void initGame(FlameGame game) {
    if (_game != null) {
      for (final connector in connectors) {
        connector.disposeGame();
      }
    }

    _game = game;
    for (final connector in connectors) {
      connector.initGame(game);
    }
  }
}
