import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:math';

import 'package:flame/camera.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/extensions.dart';
import 'package:flame/game.dart';
import 'package:flame/src/devtools/connectors/camera_connector.dart';
import 'package:flame/src/devtools/dev_tools_connector.dart';
import 'package:flame/src/devtools/widget_hit_test.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

/// The [InputConnector] is responsible for delivering synthetic taps, drags,
/// pinches, scrolls and key presses to the game, so that it can be played from
/// the Flame CLI.
///
/// Positions are in canvas coordinates, the same ones that a snapshot of the
/// game uses, and the events are delivered through the same dispatchers that
/// real input goes through. The canvas position of a component, to tap or drag
/// it without knowing where it is on the screen, is reported by the
/// `ext.flame_devtools.getComponentCanvasPosition` service extension, and the
/// one of a point in the world by `ext.flame_devtools.getWorldCanvasPosition`.
///
/// The events go straight to the game, also when a Flutter widget on top of it
/// would receive them on a real device. That widget is reported as `blockedBy`
/// in the responses, and nothing is sent when the `hitTest` parameter is true.
class InputConnector() extends DevToolsConnector {
  @override
  void init() {
    registerGameExtension(
      'ext.flame_devtools.getComponentCanvasPosition',
      (game, parameters) async {
        final anchor = parseAnchor(parameters['anchor']);
        if (anchor == null) {
          return _invalidParams(
            'The anchor has to be a name like center, or two numbers '
            'separated by a comma, got ${parameters['anchor']}.',
          );
        }
        final key = parameters['key'];
        final component = key != null
            ? DevToolsConnector.findComponentByKeyName(game, key)
            : findComponent<Component>(
                int.tryParse(parameters['id'] ?? ''),
                game: game,
              );
        if (component == null) {
          return _invalidParams(
            key != null
                ? 'No component with the key $key was found.'
                : 'No component with the id ${parameters['id']} was found.',
          );
        }
        final (:position, :error) = canvasPositionOf(
          game,
          component,
          anchor: anchor,
        );
        if (position == null) {
          return _invalidParams(error!);
        }
        return ServiceExtensionResponse.result(
          json.encode({
            'id': component.hashCode,
            'name': component.runtimeType.toString(),
            'x': position.dx,
            'y': position.dy,
          }),
        );
      },
    );

    registerGameExtension(
      'ext.flame_devtools.getWorldCanvasPosition',
      (game, parameters) async {
        final point = _offset(parameters, 'x', 'y');
        if (point == null) {
          return _invalidParams('The x and y parameters have to be numbers.');
        }
        final (:camera, error: cameraError) = CameraConnector.findCamera(
          game,
          parameters['camera'],
        );
        if (camera == null) {
          return _invalidParams(cameraError!);
        }
        final (:position, :error) = canvasPositionOfWorldPoint(
          game,
          point.toVector2(),
          camera: camera,
        );
        if (position == null) {
          return _invalidParams(error!);
        }
        return ServiceExtensionResponse.result(
          json.encode({'x': position.dx, 'y': position.dy}),
        );
      },
    );

    registerGameExtension(
      'ext.flame_devtools.tap',
      (game, parameters) async {
        final position = _offset(parameters, 'x', 'y');
        if (position == null) {
          return _invalidParams('The x and y parameters have to be numbers.');
        }
        return await _sendPointer(
          game,
          parameters,
          PointerInput.tap,
          [position],
          () => tap(game, position),
        );
      },
    );

    registerGameExtension(
      'ext.flame_devtools.drag',
      (game, parameters) async {
        final from = _offset(parameters, 'fromX', 'fromY');
        final to = _offset(parameters, 'toX', 'toY');
        if (from == null || to == null) {
          return _invalidParams(
            'The fromX, fromY, toX and toY parameters have to be numbers.',
          );
        }
        final (:steps, :duration, :error) = _timing(parameters);
        if (error != null) {
          return _invalidParams(error);
        }
        return await _sendPointer(
          game,
          parameters,
          PointerInput.drag,
          [from],
          () => drag(game, from, to, steps: steps, duration: duration),
        );
      },
    );

    registerGameExtension(
      'ext.flame_devtools.pinch',
      (game, parameters) async {
        final position = _offset(parameters, 'x', 'y');
        final move = _offset(
          {'moveX': '0', 'moveY': '0', ...parameters},
          'moveX',
          'moveY',
        );
        if (position == null || move == null) {
          return _invalidParams(
            'The x, y, moveX and moveY parameters have to be numbers.',
          );
        }
        final scale = double.tryParse(parameters['scale'] ?? '1');
        if (scale == null || !scale.isFinite || scale <= 0) {
          return _invalidParams(
            'The scale parameter has to be a positive number.',
          );
        }
        final rotation = double.tryParse(parameters['rotation'] ?? '0');
        if (rotation == null || !rotation.isFinite) {
          return _invalidParams('The rotation parameter has to be a number.');
        }
        final (:steps, :duration, :error) = _timing(parameters);
        if (error != null) {
          return _invalidParams(error);
        }
        return await _sendPointer(
          game,
          parameters,
          PointerInput.drag,
          _fingers(position, _span(game, scale), 0),
          () => pinch(
            game,
            position,
            scale: scale,
            rotation: rotation,
            move: move,
            steps: steps,
            duration: duration,
          ),
        );
      },
    );

    registerGameExtension(
      'ext.flame_devtools.scroll',
      (game, parameters) async {
        final position = _offset(parameters, 'x', 'y');
        final delta = _offset(parameters, 'deltaX', 'deltaY');
        if (position == null || delta == null) {
          return _invalidParams(
            'The x, y, deltaX and deltaY parameters have to be numbers.',
          );
        }
        return await _sendPointer(
          game,
          parameters,
          PointerInput.scroll,
          [position],
          () => scroll(game, position, delta),
        );
      },
    );

    registerGameExtension(
      'ext.flame_devtools.key',
      (game, parameters) async {
        final key = findLogicalKey(parameters['key'] ?? '');
        if (key == null) {
          return _invalidParams('Unknown key: ${parameters['key']}');
        }
        final action = parameters['action'] ?? 'press';
        if (!const ['press', 'down', 'up'].contains(action)) {
          return _invalidParams('The action has to be press, down or up.');
        }
        final error = pressKey(game, key, action: action);
        return error == null ? _success() : _invalidParams(error);
      },
    );
  }

  /// Taps the game at [position], in canvas coordinates.
  ///
  /// Returns an error message if the game has no component that handles
  /// taps, otherwise null.
  static String? tap(FlameGame game, Offset position) {
    final dispatcher = game.findByKey(const MultiTapDispatcherKey());
    if (dispatcher is! MultiTapDispatcher) {
      return 'The game has no component that handles taps, add the '
          'TapCallbacks mixin to a component first.';
    }
    final globalPosition = _toGlobal(game, position);
    final pointer = _nextPointer++;
    dispatcher
      ..onTapDown(
        TapDownEvent(
          pointer,
          game,
          TapDownDetails(
            localPosition: position,
            globalPosition: globalPosition,
            kind: PointerDeviceKind.touch,
          ),
        ),
      )
      ..onTapUp(
        TapUpEvent(
          pointer,
          game,
          TapUpDetails(
            localPosition: position,
            globalPosition: globalPosition,
            kind: PointerDeviceKind.touch,
          ),
        ),
      );
    return null;
  }

  /// Drags across the game from [from] to [to], in canvas coordinates, with
  /// [steps] updates in between.
  ///
  /// The updates are spread evenly over the [duration], and the drag ends with
  /// the velocity that it had, like with a finger that is lifted while it
  /// moves. Without a duration all the events are sent at once, and the drag
  /// ends without a velocity. The default number of steps is 10 without a
  /// duration, and 60 per second with one.
  ///
  /// Returns an error message if the game has no component that handles
  /// drags, or if it was removed during the drag, otherwise null.
  static Future<String?> drag(
    FlameGame game,
    Offset from,
    Offset to, {
    int? steps,
    Duration duration = Duration.zero,
  }) async {
    final dispatcher = game.findByKey(const MultiDragScaleDispatcherKey());
    if (dispatcher is! MultiDragScaleDispatcher || !dispatcher.hasDrag) {
      return 'The game has no component that handles drags, add the '
          'DragCallbacks mixin to a component first.';
    }
    final finger = _DragFinger(game, dispatcher, from);
    final isDone = await _overTime(
      game,
      steps: steps,
      duration: duration,
      onStep: (progress, time) {
        finger.moveTo(Offset.lerp(from, to, progress)!, time);
      },
    );
    if (!isDone) {
      finger.cancel();
      return 'The game was removed from the app during the drag.';
    }
    finger.lift(_velocity(game, from, to, duration));
    return null;
  }

  /// Pinches with two fingers around [position], in canvas coordinates, until
  /// their distance has changed by the factor [scale] and they are rotated by
  /// [rotation] radians, while the point between them moves by [move].
  ///
  /// The components with [ScaleCallbacks] receive the scale gesture, and the
  /// ones with [DragCallbacks] the drags of the two fingers, as they do from
  /// two real ones. See [drag] for the [steps] and the [duration].
  ///
  /// Returns an error message if the game has no component that handles
  /// any of them, or if it was removed during the gesture, otherwise null.
  static Future<String?> pinch(
    FlameGame game,
    Offset position, {
    double scale = 1,
    double rotation = 0,
    Offset move = Offset.zero,
    int? steps,
    Duration duration = Duration.zero,
  }) async {
    final dispatcher = game.findByKey(const MultiDragScaleDispatcherKey());
    if (dispatcher is! MultiDragScaleDispatcher ||
        !(dispatcher.hasDrag || dispatcher.hasScale)) {
      return 'The game has no component that handles pinches, add the '
          'ScaleCallbacks mixin to a component first.';
    }

    final span = _span(game, scale);
    final fingers = [
      if (dispatcher.hasDrag)
        for (final finger in _fingers(position, span, 0))
          _DragFinger(game, dispatcher, finger),
    ];
    final hasScale = dispatcher.hasScale;
    final pointer = _nextPointer++;
    var focalPoint = position;
    if (hasScale) {
      dispatcher.onScaleStart(
        ScaleStartEvent(
          pointer,
          game,
          ScaleStartDetails(
            focalPoint: _toGlobal(game, position),
            localFocalPoint: position,
            pointerCount: 2,
            sourceTimeStamp: Duration.zero,
          ),
        ),
      );
    }

    final isDone = await _overTime(
      game,
      steps: steps,
      duration: duration,
      onStep: (progress, time) {
        final currentScale = 1 + (scale - 1) * progress;
        final angle = _fingerAngle + rotation * progress;
        final previousFocalPoint = focalPoint;
        focalPoint = position + move * progress;
        final positions = _fingers(
          focalPoint,
          span * currentScale,
          rotation * progress,
        );
        for (final (i, finger) in fingers.indexed) {
          finger.moveTo(positions[i], time);
        }
        if (!hasScale) {
          return;
        }
        final globalFocalPoint = _toGlobal(game, focalPoint);
        dispatcher.onScaleUpdate(
          ScaleUpdateEvent(
            pointer,
            game,
            ScaleUpdateDetails(
              focalPoint: globalFocalPoint,
              localFocalPoint: focalPoint,
              focalPointDelta:
                  globalFocalPoint - _toGlobal(game, previousFocalPoint),
              scale: currentScale,
              horizontalScale:
                  currentScale * (cos(angle) / cos(_fingerAngle)).abs(),
              verticalScale:
                  currentScale * (sin(angle) / sin(_fingerAngle)).abs(),
              rotation: rotation * progress,
              pointerCount: 2,
              sourceTimeStamp: time,
            ),
          ),
        );
      },
    );

    if (hasScale) {
      dispatcher.onScaleEnd(
        ScaleEndEvent(
          pointer,
          ScaleEndDetails(
            velocity: isDone
                ? _velocity(game, position, position + move, duration)
                : Velocity.zero,
            pointerCount: 1,
          ),
        ),
      );
    }
    if (!isDone) {
      for (final finger in fingers) {
        finger.cancel();
      }
      return 'The game was removed from the app during the pinch.';
    }
    // The fingers move along a curve when they rotate, so their velocity is the
    // one at the end of it instead of the average.
    final focalPointEnd = position + move;
    final ends = _fingers(focalPointEnd, span * scale, rotation);
    for (final (i, finger) in fingers.indexed) {
      final offset = ends[i] - focalPointEnd;
      final movement =
          move +
          offset * ((scale - 1) / scale) +
          Offset(-offset.dy, offset.dx) * rotation;
      finger.lift(_velocity(game, ends[i] - movement, ends[i], duration));
    }
    return null;
  }

  /// Scrolls by [delta] at [position], in canvas coordinates, like a mouse
  /// wheel, where a positive delta scrolls down and to the right.
  ///
  /// Returns an error message if the game has no component that handles
  /// scrolling, otherwise null.
  static String? scroll(FlameGame game, Offset position, Offset delta) {
    final dispatcher = game.findByKey(const ScrollDispatcherKey());
    if (dispatcher is! ScrollDispatcher) {
      return 'The game has no component that handles scrolling, add the '
          'ScrollCallbacks mixin to a component first.';
    }
    dispatcher.onPointerScroll(
      ScrollEvent.fromPointerScrollEvent(
        game,
        PointerScrollEvent(
          position: _toGlobal(game, position),
          scrollDelta: delta,
        ),
      ),
    );
    return null;
  }

  /// The id of the next synthetic pointer, so that gestures that overlap in
  /// time are kept apart. It starts high enough to not be the id of a real one.
  static int _nextPointer = 1 << 30;

  /// The direction from one finger of a pinch to the other when it starts. It
  /// is diagonal so that both of the axes have a distance to scale.
  static const _fingerAngle = pi / 4;

  /// The distance between the fingers when a pinch by [scale] starts, chosen so
  /// that they are half of the shortest side of the game apart where they are
  /// furthest apart.
  static double _span(FlameGame game, double scale) {
    final longest = min(game.canvasSize.x, game.canvasSize.y) / 2;
    return longest / max(scale, 1);
  }

  /// The positions of the two fingers of a pinch around [focalPoint].
  static List<Offset> _fingers(
    Offset focalPoint,
    double span,
    double rotation,
  ) {
    final offset = Offset.fromDirection(_fingerAngle + rotation, span / 2);
    return [focalPoint - offset, focalPoint + offset];
  }

  /// Calls [onStep] for each of the [steps] of a gesture, spread evenly over
  /// the [duration], with the progress from 0 to 1 and the time since the
  /// gesture started.
  ///
  /// Everything happens synchronously without a duration. Returns false if the
  /// game was removed from the widget tree before the gesture was done.
  static Future<bool> _overTime(
    FlameGame game, {
    required int? steps,
    required Duration duration,
    required void Function(double progress, Duration time) onStep,
  }) async {
    final wasAttached = game.isAttached;
    // This clock follows the fake time in widget tests.
    final stopwatch = duration == Duration.zero
        ? null
        : (GestureBinding.instance.samplingClock.stopwatch()..start());
    final stepCount =
        steps ??
        (stopwatch == null
            ? 10
            : max(1, (duration.inMicroseconds * 60 / 1e6).round()));
    for (var i = 1; i <= stepCount; i++) {
      final progress = i / stepCount;
      final time = duration * progress;
      if (stopwatch != null) {
        final remaining = time - stopwatch.elapsed;
        await Future<void>.delayed(
          remaining.isNegative ? Duration.zero : remaining,
        );
        if (wasAttached && !game.isAttached) {
          return false;
        }
      }
      onStep(progress, time);
    }
    return true;
  }

  /// The velocity of a finger that moves evenly from [from] to [to].
  static Velocity _velocity(
    FlameGame game,
    Offset from,
    Offset to,
    Duration duration,
  ) {
    if (duration == Duration.zero) {
      return Velocity.zero;
    }
    return Velocity(
      pixelsPerSecond:
          (_toGlobal(game, to) - _toGlobal(game, from)) /
          (duration.inMicroseconds / 1e6),
    );
  }

  /// Reads the `steps` and the `duration`, in seconds, of a gesture.
  static ({int? steps, Duration duration, String? error}) _timing(
    Map<String, String> parameters,
  ) {
    final steps = int.tryParse(parameters['steps'] ?? '1');
    final seconds = double.tryParse(parameters['duration'] ?? '0');
    final String? error;
    if (steps == null || steps < 1) {
      error = 'The steps parameter has to be at least 1.';
    } else if (seconds == null || !seconds.isFinite || seconds < 0) {
      error =
          'The duration parameter has to be a number of seconds that is not '
          'negative.';
    } else {
      error = null;
    }
    return (
      steps: parameters.containsKey('steps') ? steps : null,
      duration: error == null
          ? Duration(microseconds: (seconds! * 1e6).round())
          : Duration.zero,
      error: error,
    );
  }

  /// Calls [send] for a gesture whose pointers first touch the game at
  /// [positions], and responds with the widget that would have received one of
  /// them on a real device instead of the game.
  ///
  /// Nothing is sent when there is such a widget and the `hitTest` parameter is
  /// true.
  static Future<ServiceExtensionResponse> _sendPointer(
    FlameGame game,
    Map<String, String> parameters,
    PointerInput input,
    List<Offset> positions,
    FutureOr<String?> Function() send,
  ) async {
    String? blockedBy;
    for (final position in positions) {
      blockedBy = widgetBlocking(game, _toGlobal(game, position), input);
      if (blockedBy != null) {
        break;
      }
    }
    if (blockedBy != null && parameters['hitTest'] == 'true') {
      return _invalidParams(
        'Nothing was sent, since a real touch would go to $blockedBy instead '
        'of the game.',
      );
    }
    final error = await send();
    return error == null
        ? ServiceExtensionResponse.result(
            json.encode({'success': true, 'blockedBy': blockedBy}),
          )
        : _invalidParams(error);
  }

  /// Converts a [position] in canvas coordinates to the global coordinates of
  /// the app, which the events calculate their positions in the game from.
  static Offset _toGlobal(FlameGame game, Offset position) {
    return game.convertLocalToGlobalCoordinate(position.toVector2()).toOffset();
  }

  /// Finds the position of [anchor] within [component] in canvas coordinates,
  /// the same ones that [tap] and [drag] take.
  ///
  /// The position goes through the transforms of all the ancestors of the
  /// component, and for a component in a [World] through the viewfinder and
  /// the viewport of the camera that shows the world, which is
  /// [FlameGame.camera] when it shows the world and otherwise the first other
  /// camera that does, not counting the cameras within the world itself.
  ///
  /// Returns an error message instead of a position if the component is not a
  /// [PositionComponent], or if it is not visible on the canvas.
  static ({Offset? position, String? error}) canvasPositionOf(
    FlameGame game,
    Component component, {
    Anchor anchor = Anchor.center,
  }) {
    final description =
        'The component ${component.runtimeType} ${component.hashCode}';
    if (component is! PositionComponent) {
      return _failure(
        '$description is not a PositionComponent, so it has no position to '
        'target.',
      );
    }

    return _toCanvas(
      game,
      description,
      component,
      Vector2(anchor.x * component.width, anchor.y * component.height),
    );
  }

  /// Finds the position of [worldPoint] in canvas coordinates, through the
  /// [camera] that shows the world.
  ///
  /// Returns an error message instead of a position if the point is not visible
  /// on the canvas.
  static ({Offset? position, String? error}) canvasPositionOfWorldPoint(
    FlameGame game,
    Vector2 worldPoint, {
    required CameraComponent camera,
  }) {
    return _toCanvas(
      game,
      'The world position ${worldPoint.x},${worldPoint.y}',
      camera.viewfinder,
      worldPoint,
    );
  }

  /// Moves [localPoint] from the local coordinates of [component] to the
  /// canvas, see [canvasPositionOf].
  static ({Offset? position, String? error}) _toCanvas(
    FlameGame game,
    String description,
    Component component,
    Vector2 localPoint,
  ) {
    Vector2? point = localPoint;
    var current = component;
    final visitedWorlds = <World>{};
    while (!identical(current, game)) {
      var parent = current.parent;
      if (current is World) {
        final camera = CameraConnector.cameraOf(game, current);
        if (camera == null || !visitedWorlds.add(current)) {
          return _failure('$description is in a world that no camera shows.');
        }
        point = _throughCamera(camera, point!);
        parent = camera.parent;
      } else if (current is Viewfinder && parent is CameraComponent) {
        point = (parent.world?.isMounted ?? false)
            ? _throughCamera(parent, point!)
            : null;
      } else if (current is Route && !current.isRendered) {
        point = null;
      } else {
        if (current is CoordinateTransform) {
          point = (current as CoordinateTransform).localToParent(point!);
        }
        if (parent is CameraComponent &&
            !identical(current, parent.viewport) &&
            point != null) {
          point = identical(current, parent.backdrop)
              ? _throughViewport(parent, point)
              : null;
        }
      }
      if (point == null) {
        return _failure('$description is not visible on the canvas.');
      }
      if (parent == null) {
        return _failure('$description is not mounted in the game.');
      }
      current = parent;
    }

    final position = point!.toOffset();
    final canvasSize = game.canvasSize;
    if (position.dx < 0 ||
        position.dy < 0 ||
        position.dx > canvasSize.x ||
        position.dy > canvasSize.y) {
      return _failure(
        '$description is not visible on the canvas, it is at '
        '${position.dx},${position.dy}.',
      );
    }
    return (position: position, error: null);
  }

  /// Parses an anchor given as a name like `center` or `topLeft`, or as two
  /// numbers separated by a comma, where `0,0` is the top left corner and
  /// `1,1` the bottom right corner.
  ///
  /// A null [value] is the center, and an invalid one returns null.
  static Anchor? parseAnchor(String? value) {
    if (value == null) {
      return Anchor.center;
    }
    for (final anchor in Anchor.values) {
      if (anchor.name.toLowerCase() == value.toLowerCase()) {
        return anchor;
      }
    }
    final parts = value.split(',').map(double.tryParse).toList();
    if (parts.length != 2 || parts.any((p) => p == null || !p.isFinite)) {
      return null;
    }
    return Anchor(parts[0]!, parts[1]!);
  }

  /// Moves [point] from the coordinates of the world of [camera] to the
  /// coordinates of the parent of [camera], or to null if the viewport does
  /// not show it.
  static Vector2? _throughCamera(CameraComponent camera, Vector2 point) {
    return _throughViewport(camera, camera.viewfinder.localToParent(point));
  }

  /// Moves [point] from the coordinates that the viewport of [camera] renders
  /// the world and the backdrop in to the coordinates of the parent of
  /// [camera], or to null if the viewport clips it.
  static Vector2? _throughViewport(CameraComponent camera, Vector2 point) {
    if (!camera.viewport.containsLocalPoint(point)) {
      return null;
    }
    return camera.viewport.localToParent(point);
  }

  static ({Offset? position, String? error}) _failure(String error) {
    return (position: null, error: error);
  }

  /// Presses [key] in the game, where [action] is `press` for a key down
  /// followed by a key up, or `down` or `up` for one of them.
  ///
  /// Returns an error message if the game does not handle keyboard events,
  /// otherwise null.
  static String? pressKey(
    FlameGame game,
    LogicalKeyboardKey key, {
    String action = 'press',
  }) {
    if (game is! KeyboardEvents) {
      return 'The game does not handle keyboard events, mix in '
          'HasKeyboardHandlerComponents or KeyboardEvents first.';
    }
    final keyboardGame = game as KeyboardEvents;
    final physicalKey = _physicalKey(key);
    if (action != 'up') {
      keyboardGame.onKeyEvent(
        KeyDownEvent(
          physicalKey: physicalKey,
          logicalKey: key,
          character: key.keyLabel.length == 1 ? key.keyLabel : null,
          timeStamp: Duration.zero,
        ),
        {key},
      );
    }
    if (action != 'down') {
      keyboardGame.onKeyEvent(
        KeyUpEvent(
          physicalKey: physicalKey,
          logicalKey: key,
          timeStamp: Duration.zero,
        ),
        {},
      );
    }
    return null;
  }

  /// Finds the logical key with the given [name], which is matched without
  /// regard to case, spaces and underscores against the names of the keys,
  /// such as `arrowLeft`, `space`, `enter`, `a` or `digit1`.
  static LogicalKeyboardKey? findLogicalKey(String name) {
    final wanted = _normalize(name);
    if (wanted.isEmpty) {
      return null;
    }
    for (final key in LogicalKeyboardKey.knownLogicalKeys) {
      final debugName = _normalize(key.debugName ?? '');
      if (debugName == wanted ||
          (debugName.startsWith('key') && debugName.substring(3) == wanted) ||
          _normalize(key.keyLabel) == wanted) {
        return key;
      }
    }
    return null;
  }

  static PhysicalKeyboardKey _physicalKey(LogicalKeyboardKey key) {
    final wanted = _normalize(key.debugName ?? '');
    for (final physicalKey in PhysicalKeyboardKey.knownPhysicalKeys) {
      if (_normalize(physicalKey.debugName ?? '') == wanted) {
        return physicalKey;
      }
    }
    return const PhysicalKeyboardKey(0);
  }

  static String _normalize(String name) {
    return name.toLowerCase().replaceAll(RegExp('[ _]'), '');
  }

  static Offset? _offset(
    Map<String, String> parameters,
    String xName,
    String yName,
  ) {
    final x = double.tryParse(parameters[xName] ?? '');
    final y = double.tryParse(parameters[yName] ?? '');
    if (x == null || y == null || !x.isFinite || !y.isFinite) {
      return null;
    }
    return Offset(x, y);
  }

  static ServiceExtensionResponse _success() {
    return ServiceExtensionResponse.result(json.encode({'success': true}));
  }

  static ServiceExtensionResponse _invalidParams(String message) {
    return ServiceExtensionResponse.error(
      ServiceExtensionResponse.invalidParams,
      message,
    );
  }
}

/// A finger that drags across the [game], from where it is when it is created
/// until it is lifted or cancelled.
class _DragFinger(
  final FlameGame game,
  final MultiDragScaleDispatcher dispatcher,
  var Offset _position,
) {
  this {
    dispatcher.onDragStart(
      DragStartEvent(
        _pointer,
        game,
        DragStartDetails(
          sourceTimeStamp: Duration.zero,
          localPosition: _position,
          globalPosition: InputConnector._toGlobal(game, _position),
        ),
      ),
    );
  }

  final int _pointer = InputConnector._nextPointer++;

  void moveTo(Offset position, Duration time) {
    final previousGlobalPosition = InputConnector._toGlobal(game, _position);
    final globalPosition = InputConnector._toGlobal(game, position);
    _position = position;
    dispatcher.onDragUpdate(
      DragUpdateEvent(
        _pointer,
        game,
        DragUpdateDetails(
          sourceTimeStamp: time,
          localPosition: position,
          globalPosition: globalPosition,
          delta: globalPosition - previousGlobalPosition,
        ),
      ),
    );
  }

  void lift(Velocity velocity) {
    dispatcher.onDragEnd(
      DragEndEvent(
        _pointer,
        DragEndDetails(
          velocity: velocity,
          localPosition: _position,
          globalPosition: InputConnector._toGlobal(game, _position),
        ),
      ),
    );
  }

  void cancel() => dispatcher.onDragCancel(DragCancelEvent(_pointer));
}
