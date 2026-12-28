import 'package:flame/game.dart';
import 'package:flame/src/devtools/component_inspector.dart';
import 'package:flame/src/devtools/connectors/component_count_connector.dart';
import 'package:flame/src/devtools/connectors/component_inspector_connector.dart';
import 'package:flame/src/devtools/connectors/component_rendering_connector.dart';
import 'package:flame/src/devtools/connectors/component_snapshot_connector.dart';
import 'package:flame/src/devtools/connectors/component_tree_connector.dart';
import 'package:flame/src/devtools/connectors/debug_mode_connector.dart';
import 'package:flame/src/devtools/connectors/game_loop_connector.dart';
import 'package:flame/src/devtools/connectors/game_snapshot_connector.dart';
import 'package:flame/src/devtools/connectors/hot_reload_connector.dart';
import 'package:flame/src/devtools/connectors/image_cache_connector.dart';
import 'package:flame/src/devtools/connectors/input_connector.dart';
import 'package:flame/src/devtools/connectors/overlay_navigation_connector.dart';
import 'package:flame/src/devtools/connectors/position_component_attributes_connector.dart';
import 'package:flame/src/devtools/connectors/text_component_connector.dart';
import 'package:flame/src/devtools/dev_tools_connector.dart';

/// When [DevToolsService] is initialized by the [FlameGame] it will call
/// the `init` method for all [DevToolsConnector]s so that they can register
/// service extensions which are the ones that makes it possible for the
/// devtools extension to communicate with the game.
///
/// Do note that if you have multiple games in your app, only the last one
/// created will be connected to the devtools. If you want to change it to
/// another game instance you can call [DevToolsService.initWithGame] with
/// the game instance that you want to observe.
class DevToolsService._() {
  static final instance = DevToolsService._();

  /// Initializes the service with the given game instance.
  factory DevToolsService.initWithGame(FlameGame game) {
    instance.initGame(game);
    return instance;
  }

  FlameGame? _game;
  FlameGame get game => _game!;

  final _inspectorConnector = ComponentInspectorConnector();

  /// The list of available connectors.
  ///
  /// The connectors of Flame are in this list from the start. A connector from
  /// another package, which should be available after the game was created,
  /// is added with [registerConnector].
  late final connectors = <DevToolsConnector>[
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
    ImageCacheConnector(),
    HotReloadConnector(),
  ];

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
