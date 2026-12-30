import 'package:flame_cli/src/expressions.dart';
import 'package:flame_cli/src/flame_cli_exception.dart';
import 'package:flame_cli/src/game_responses.dart';
import 'package:io/io.dart';
import 'package:vm_service/vm_service.dart' hide Error;
import 'package:vm_service/vm_service_io.dart';

/// A connection to a Flame game that is running in debug mode, through the
/// service extensions that Flame registers for the DevTools extension.
class FlameConnection._(
  /// The URI of the Dart VM Service that the connection was made to, as it
  /// was passed to [connect].
  final String uri,
  final VmService _service,
  final String _isolateId,
  final Set<String> _extensions,
) {
  /// Creates a connection through a [service] that is already connected, to
  /// the isolate with [isolateId] that registered the Flame [extensions].
  FlameConnection.withService(
    String uri,
    VmService service,
    String isolateId,
    Set<String> extensions,
  ) : this._(uri, service, isolateId, extensions);

  static const _extensionPrefix = 'ext.flame_devtools.';

  /// The Dart VM Service, for the commands that read and change objects of
  /// the game directly, instead of through the service extensions.
  VmService get service => _service;

  /// The id of the isolate that runs the game.
  String get isolateId => _isolateId;

  /// Connects to the Dart VM Service at [uri] and finds the isolate that runs
  /// the Flame game.
  ///
  /// The service extensions of Flame are registered when the first game is
  /// created. When the app shows its widgets but has no game yet, they are
  /// registered now, for the commands that aren't about a game.
  ///
  /// The [uri] can either be the http URI that `flutter run` prints, or the
  /// web socket URI of the service.
  static Future<FlameConnection> connect(String uri) async {
    final VmService service;
    try {
      service = await vmServiceConnectUri(webSocketUri(uri).toString());
    } on Object catch (error, stackTrace) {
      Error.throwWithStackTrace(
        FlameCliException(
          'Could not connect to the Dart VM Service at $uri: $error',
          exitCode: ExitCode.unavailable,
        ),
        stackTrace,
      );
    }

    try {
      final vm = await service.getVM();
      for (final isolateReference in vm.isolates ?? <IsolateRef>[]) {
        final Isolate isolate;
        try {
          isolate = await service.getIsolate(isolateReference.id!);
        } on SentinelException {
          continue;
        }
        var extensions = _flameExtensions(isolate);
        // Some are also registered when an app adds an inspector or a connector
        // of its own before there is a game.
        if (!extensions.contains('${_extensionPrefix}getWidgets') &&
            await registerFlameExtensions(service, isolate)) {
          extensions = _flameExtensions(await service.getIsolate(isolate.id!));
        }
        if (extensions.isNotEmpty) {
          return FlameConnection._(uri, service, isolate.id!, extensions);
        }
      }
    } on Object catch (error, stackTrace) {
      await service.dispose();
      Error.throwWithStackTrace(
        FlameCliException(
          'Could not list the isolates of the Dart VM Service at $uri: $error',
          exitCode: ExitCode.unavailable,
        ),
        stackTrace,
      );
    }

    await service.dispose();
    throw const FlameCliException(
      'No Flame game was found. Make sure that the app is running in debug '
      'mode, that it has started, and that it uses the latest version of '
      'Flame, or that a FlameGame has been created.',
      exitCode: ExitCode.unavailable,
    );
  }

  static Set<String> _flameExtensions(Isolate isolate) {
    return {
      ...?isolate.extensionRPCs?.where(
        (extension) => extension.startsWith(_extensionPrefix),
      ),
    };
  }

  /// Calls the `ext.flame_devtools.[method]` service extension with [args]
  /// and returns the decoded response.
  Future<Map<String, dynamic>> call(
    String method, {
    Map<String, String>? args,
  }) async {
    final extension = '$_extensionPrefix$method';
    if (!_extensions.contains(extension)) {
      throw FlameCliException(
        'The running game does not support $extension, update Flame to the '
        'latest version.',
        exitCode: ExitCode.unavailable,
      );
    }

    try {
      final response = await _service.callServiceExtension(
        extension,
        isolateId: _isolateId,
        args: args,
      );
      return response.json ?? {};
    } on RPCError catch (error, stackTrace) {
      if (_isDisconnected(error)) {
        Error.throwWithStackTrace(
          const FlameCliException(
            'The game is no longer running, the connection to it was closed.',
            exitCode: ExitCode.unavailable,
          ),
          stackTrace,
        );
      }
      Error.throwWithStackTrace(
        FlameCliException(
          error.details ?? error.message,
          exitCode: error.code == RPCErrorKind.kInvalidParams.code
              ? ExitCode.data
              : ExitCode.software,
        ),
        stackTrace,
      );
    } on SentinelException catch (error, stackTrace) {
      Error.throwWithStackTrace(
        FlameCliException(
          'The game is no longer running: ${error.sentinel.valueAsString}',
          exitCode: ExitCode.unavailable,
        ),
        stackTrace,
      );
    }
  }

  /// Whether the running game has the `ext.flame_devtools.[method]` service
  /// extension, which depends on its version of Flame.
  bool supports(String method) =>
      _extensions.contains('$_extensionPrefix$method');

  Future<void> dispose() => _service.dispose();

  static bool _isDisconnected(RPCError error) {
    return error.code == RPCErrorKind.kServiceDisappeared.code ||
        error.code == RPCErrorKind.kConnectionDisposed.code ||
        (error.code == RPCErrorKind.kServerError.code &&
            error.message == RPCErrorKind.kConnectionDisposed.message);
  }
}

/// The service extensions of the game, with typed arguments and results.
///
/// They are built on [FlameConnection.call], which is the only place where
/// the JSON responses of the game are handled untyped.
extension FlameServiceExtensions on FlameConnection {
  /// The games of the app, where the current one is the game that the calls of
  /// this connection go to.
  Future<List<GameInfo>> getGames() async {
    final response = await call('getGames');
    return [
      for (final game in response['games'] as List? ?? const [])
        GameInfo.fromJson(game as Map<String, dynamic>),
    ];
  }

  /// The component tree of the game, or null if the game has no tree.
  ///
  /// With [needsKeys] it fails if the running game is too old to report the
  /// keys of the components, instead of returning them all without a key.
  Future<ComponentNode?> getComponentTree({bool needsKeys = false}) async {
    final response = await call('getComponentTree');
    final tree = response['component_tree'] as Map<String, dynamic>?;
    if (needsKeys && tree != null && !tree.containsKey('key')) {
      throw _keysNotSupported;
    }
    return tree == null ? null : ComponentNode.fromJson(tree);
  }

  /// The details of the [component].
  Future<ComponentInfo> getComponentInfo(ComponentReference component) async {
    try {
      return ComponentInfo.fromJson(
        await call('getComponentInfo', args: component.args),
      );
    } on FlameCliException catch (error, stackTrace) {
      // Older versions of Flame ignore the key and miss the id instead.
      if (component is ComponentKeyName &&
          error.message.contains('No component with the id null')) {
        Error.throwWithStackTrace(_keysNotSupported, stackTrace);
      }
      rethrow;
    }
  }

  /// The id of the [component], which is looked up in the game when it is given
  /// by its key.
  Future<int> getComponentId(ComponentReference component) async {
    return switch (component) {
      ComponentId(:final id) => id,
      ComponentKeyName() => (await getComponentInfo(component)).id,
    };
  }

  static const _keysNotSupported = FlameCliException(
    'The running game does not support finding components by their key, '
    'update Flame to the latest version.',
    exitCode: ExitCode.unavailable,
  );

  /// Sets an [attribute] of the position component with the given [id] to
  /// [value], in the format that the `setPositionComponentAttributes`
  /// service extension expects.
  Future<void> setPositionComponentAttribute(
    int id,
    String attribute,
    String value,
  ) async {
    await call(
      'setPositionComponentAttributes',
      args: {'id': '$id', 'attribute': attribute, 'value': value},
    );
  }

  /// Whether the game loop is paused.
  Future<bool> getPaused() async {
    final response = await call('getPaused');
    return response['paused'] == true;
  }

  /// Pauses or resumes the game loop.
  Future<void> setPaused({required bool paused}) async {
    await call('setPaused', args: {'paused': '$paused'});
  }

  /// Advances the paused game by one frame of [time] seconds.
  Future<void> step(double time) async {
    await call('step', args: {'step_time': '$time'});
  }

  /// Whether the debug mode is on for the game, or for the component with
  /// the given [id].
  Future<bool> getDebugMode({int? id}) async {
    final response = await call('getDebugMode', args: {'id': ?id?.toString()});
    return response['debug_mode'] == true;
  }

  /// Turns the debug mode on or off for the game, or for the component with
  /// the given [id].
  Future<void> setDebugMode({required bool debugMode, int? id}) async {
    await call(
      'setDebugMode',
      args: {'debug_mode': '$debugMode', 'id': ?id?.toString()},
    );
  }

  /// The registered and the shown overlays of the game.
  Future<Overlays> getOverlays() async {
    return Overlays.fromJson(await call('getOverlays'));
  }

  /// Shows or hides the [overlay].
  Future<void> setOverlay(String overlay, {required bool active}) async {
    await call('setOverlay', args: {'overlay': overlay, 'active': '$active'});
  }

  /// Shows the [overlay] and hides all the other ones.
  Future<void> navigateToOverlay(String overlay) async {
    await call('navigateToOverlay', args: {'overlay': overlay});
  }

  /// Renders the game through the camera, or the world directly when
  /// [world] is true or a [rect] in world coordinates is given.
  ///
  /// See [SnapshotOptions] for the other [options].
  Future<Snapshot> getGameSnapshot({
    required double pixelRatio,
    bool world = false,
    WorldRect? rect,
    SnapshotOptions options = const SnapshotOptions(),
  }) async {
    return Snapshot.fromJson(
      await call(
        'getGameSnapshot',
        args: {
          'pixelRatio': '$pixelRatio',
          if (world) 'world': 'true',
          if (rect != null)
            'rect': '${rect.x},${rect.y},${rect.width},${rect.height}',
          ...options.args,
        },
      ),
    );
  }

  /// Renders the component with the given [id].
  ///
  /// See [SnapshotOptions] for the other [options].
  Future<Snapshot> getComponentSnapshot(
    int id, {
    required double pixelRatio,
    SnapshotOptions options = const SnapshotOptions(),
  }) async {
    return Snapshot.fromJson(
      await call(
        'getComponentSnapshot',
        args: {'id': '$id', 'pixelRatio': '$pixelRatio', ...options.args},
      ),
    );
  }

  /// Where the [component] is on the canvas, at its [anchor], which is either
  /// a name like `center` or `x,y` between 0 and 1, and the center when it is
  /// not given.
  Future<Vector2> getComponentCanvasPosition(
    ComponentReference component, {
    String? anchor,
  }) async {
    final response = await call(
      'getComponentCanvasPosition',
      args: {...component.args, 'anchor': ?anchor},
    );
    return (
      x: (response['x'] as num).toDouble(),
      y: (response['y'] as num).toDouble(),
    );
  }

  /// Where the point at [position] in the world is on the canvas, through the
  /// [camera] with the given id or key, or the camera of the game.
  Future<Vector2> getWorldCanvasPosition(
    Vector2 position, {
    String? camera,
  }) async {
    final response = await call(
      'getWorldCanvasPosition',
      args: {'x': '${position.x}', 'y': '${position.y}', 'camera': ?camera},
    );
    return (
      x: (response['x'] as num).toDouble(),
      y: (response['y'] as num).toDouble(),
    );
  }

  /// Taps the game at [position], in canvas coordinates.
  ///
  /// Returns the widget that would have received the tap on a real device, when
  /// there is one on top of the game. With [hitTest] the call fails in that
  /// case and nothing is sent. This also holds for the other kinds of input
  /// below.
  Future<String?> tap(Vector2 position, {bool hitTest = false}) {
    return _sendPointer('tap', {
      'x': '${position.x}',
      'y': '${position.y}',
    }, hitTest: hitTest);
  }

  /// Drags across the game from [from] to [to], in canvas coordinates, with
  /// [steps] updates in between that are spread over [duration] seconds.
  Future<String?> drag(
    Vector2 from,
    Vector2 to, {
    required int steps,
    double duration = 0,
    bool hitTest = false,
  }) {
    return _sendPointer(
      'drag',
      {
        'fromX': '${from.x}',
        'fromY': '${from.y}',
        'toX': '${to.x}',
        'toY': '${to.y}',
        'steps': '$steps',
      },
      duration: duration,
      hitTest: hitTest,
    );
  }

  /// Pinches with two fingers around [position], in canvas coordinates, until
  /// their distance has changed by the factor [scale] and they are rotated by
  /// [rotation] radians, while the point between them moves by [move].
  Future<String?> pinch(
    Vector2 position, {
    required int steps,
    double scale = 1,
    double rotation = 0,
    Vector2 move = (x: 0, y: 0),
    double duration = 0,
    bool hitTest = false,
  }) {
    return _sendPointer(
      'pinch',
      {
        'x': '${position.x}',
        'y': '${position.y}',
        'scale': '$scale',
        'rotation': '$rotation',
        'moveX': '${move.x}',
        'moveY': '${move.y}',
        'steps': '$steps',
      },
      duration: duration,
      hitTest: hitTest,
    );
  }

  /// Scrolls by [delta] at [position], in canvas coordinates.
  Future<String?> scroll(
    Vector2 position,
    Vector2 delta, {
    bool hitTest = false,
  }) {
    return _sendPointer('scroll', {
      'x': '${position.x}',
      'y': '${position.y}',
      'deltaX': '${delta.x}',
      'deltaY': '${delta.y}',
    }, hitTest: hitTest);
  }

  Future<String?> _sendPointer(
    String method,
    Map<String, String> args, {
    required bool hitTest,
    double duration = 0,
  }) async {
    // Older versions of Flame ignore the parameters that they don't know, so
    // they would send the input anyway. The pinch was added together with them.
    if ((duration > 0 || hitTest) && !supports('pinch')) {
      throw const FlameCliException(
        'Nothing was sent, since the running game does not support the '
        'duration and the hit test. Update Flame to the latest version.',
        exitCode: ExitCode.unavailable,
      );
    }
    final response = await call(
      method,
      args: {
        ...args,
        if (duration > 0) 'duration': '$duration',
        if (hitTest) 'hitTest': 'true',
      },
    );
    return response['blockedBy'] as String?;
  }

  /// What the [camera] with the given id or key shows, or the camera of the
  /// game.
  Future<CameraInfo> getCamera({String? camera}) async {
    return CameraInfo.fromJson(
      await call('getCamera', args: {'camera': ?camera}),
    );
  }

  /// Changes the [zoom] of the [camera], and moves it to a [position] in the
  /// world or to the [anchor] of a [component].
  Future<CameraInfo> setCamera({
    String? camera,
    Vector2? position,
    ComponentReference? component,
    String? anchor,
    double? zoom,
  }) async {
    return CameraInfo.fromJson(
      await call(
        'setCamera',
        args: {
          'camera': ?camera,
          'x': ?position?.x.toString(),
          'y': ?position?.y.toString(),
          ...?component?.args,
          'anchor': ?anchor,
          'zoom': ?zoom?.toString(),
        },
      ),
    );
  }

  /// The widgets of the app that match the [query], or the texts, buttons and
  /// text fields when it is empty.
  ///
  /// The ones that aren't visible, for example because they are scrolled out
  /// of view, are only included with [offScreen].
  Future<List<WidgetInfo>> getWidgets({
    WidgetQuery query = const WidgetQuery(),
    bool offScreen = false,
  }) async {
    final response = await call(
      'getWidgets',
      args: {...query.args, if (offScreen) 'offScreen': 'true'},
    );
    return [
      for (final widget in response['widgets'] as List? ?? const [])
        WidgetInfo.fromJson(widget as Map<String, dynamic>),
    ];
  }

  /// Taps the app at [position], in logical pixels from its top left corner.
  Future<void> tapApp(Vector2 position) async {
    await call('tapWidget', args: {'x': '${position.x}', 'y': '${position.y}'});
  }

  /// Taps the widget that matches the [query], and returns it as it was before
  /// the tap, together with the position of the tap.
  Future<({WidgetInfo widget, Vector2 position})> tapWidget(
    WidgetQuery query,
  ) async {
    final response = await call('tapWidget', args: query.args);
    final [x as num, y as num] = response['position'] as List;
    return (
      widget: WidgetInfo.fromJson(response['widget'] as Map<String, dynamic>),
      position: (x: x.toDouble(), y: y.toDouble()),
    );
  }

  /// Replaces the content of the text field that matches the [query], or of
  /// the focused one when it is empty, with [text], and returns the field.
  Future<WidgetInfo> enterText(
    WidgetQuery query,
    String text, {
    bool submit = false,
  }) async {
    final response = await call(
      'enterText',
      args: {...query.args, 'text': text, if (submit) 'submit': 'true'},
    );
    return WidgetInfo.fromJson(response['widget'] as Map<String, dynamic>);
  }

  /// Renders the whole app, with the game and all the widgets.
  Future<Snapshot> getAppSnapshot({
    required double pixelRatio,
    int? maxSize,
  }) async {
    return Snapshot.fromJson(
      await call(
        'getAppSnapshot',
        args: {
          'pixelRatio': '$pixelRatio',
          ...SnapshotOptions(maxSize: maxSize).args,
        },
      ),
    );
  }

  /// Presses, holds down or releases the [key].
  Future<void> key(String key, {KeyAction action = KeyAction.press}) async {
    await call('key', args: {'key': key, 'action': action.name});
  }
}

/// Converts the http URI that `flutter run` prints for the Dart VM Service
/// to the web socket URI that the service is connected through.
Uri webSocketUri(String uri) {
  final parsed = Uri.parse(uri.trim());
  final scheme = switch (parsed.scheme) {
    'https' || 'wss' => 'wss',
    _ => 'ws',
  };
  final segments = parsed.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.isEmpty || segments.last != 'ws') {
    segments.add('ws');
  }
  return parsed.replace(scheme: scheme, pathSegments: segments);
}
