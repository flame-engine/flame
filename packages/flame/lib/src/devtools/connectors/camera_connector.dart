import 'dart:convert';
import 'dart:developer';

import 'package:flame/camera.dart';
import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame/src/devtools/connectors/input_connector.dart';
import 'package:flame/src/devtools/dev_tools_connector.dart';

/// The [CameraConnector] is responsible for reading and changing which part of
/// the world a camera shows, so that the Flame CLI can move around in worlds
/// that are larger than the screen.
///
/// The requests are about [FlameGame.camera], unless the `camera` parameter has
/// the id or the name of the `ComponentKey` of another one.
class CameraConnector() extends DevToolsConnector {
  @override
  void init() {
    registerGameExtension(
      'ext.flame_devtools.getCamera',
      (game, parameters) async {
        final (:camera, :error) = findCamera(game, parameters['camera']);
        return camera == null
            ? _invalidParams(error!)
            : ServiceExtensionResponse.result(json.encode(_toJson(camera)));
      },
    );

    registerGameExtension(
      'ext.flame_devtools.setCamera',
      (game, parameters) async => _changeCamera(game, parameters),
    );

    // These are not parameters of setCamera, since a version of Flame that
    // doesn't know them would ignore them and report a success.
    registerGameExtension(
      'ext.flame_devtools.followComponent',
      (game, parameters) async {
        if (!parameters.containsKey('id') && !parameters.containsKey('key')) {
          return _invalidParams('The id or key parameter is required.');
        }
        return _changeCamera(game, parameters, follow: true);
      },
    );
    registerGameExtension(
      'ext.flame_devtools.stopFollowing',
      (game, parameters) async =>
          _changeCamera(game, parameters, stopFollowing: true),
    );
  }

  /// Applies the zoom in [parameters], and moves the camera to the position or
  /// the component in them.
  ///
  /// With [follow] the camera also stays on the component, and with
  /// [stopFollowing] it stays where it is, without the component that it
  /// followed.
  ServiceExtensionResponse _changeCamera(
    FlameGame game,
    Map<String, String> parameters, {
    bool follow = false,
    bool stopFollowing = false,
  }) {
    final zoomParameter = parameters['zoom'];
    final zoom = double.tryParse(zoomParameter ?? '1');
    if (zoom == null || !zoom.isFinite || zoom <= 0) {
      return _invalidParams('The zoom has to be a positive number.');
    }

    final cameraReference = parameters['camera'];
    final CameraComponent? camera;
    final String? error;
    Vector2? position;
    PositionComponent? component;
    if (parameters.containsKey('id') || parameters.containsKey('key')) {
      final target = _findTarget(game, parameters);
      if (target.component == null) {
        return _invalidParams(target.error!);
      }
      position = target.position;
      component = target.component;
      final world = target.component!.ancestors().whereType<World>();
      if (cameraReference == null && world.isNotEmpty) {
        camera = cameraOf(game, world.first);
        error = 'No camera shows the world of the component.';
      } else {
        (:camera, :error) = findCamera(game, cameraReference);
      }
      if (camera != null && !identical(camera.world, world.firstOrNull)) {
        return _invalidParams(
          'The component ${target.component.runtimeType} '
          '${target.component.hashCode} is not in the world that the camera '
          'shows.',
        );
      }
    } else {
      (:camera, :error) = findCamera(game, cameraReference);
      if (parameters.containsKey('x') || parameters.containsKey('y')) {
        final x = double.tryParse(parameters['x'] ?? '');
        final y = double.tryParse(parameters['y'] ?? '');
        if (x == null || y == null || !x.isFinite || !y.isFinite) {
          return _invalidParams('The x and y parameters have to be numbers.');
        }
        position = Vector2(x, y);
      }
    }
    if (camera == null) {
      return _invalidParams(error!);
    }

    if (position != null || stopFollowing) {
      // Something that the camera was just told to follow is only added to it
      // in the next update, and couldn't be stopped before that.
      game.processLifecycleEvents();
    }
    final viewfinder = camera.viewfinder;
    final stoppedFollowing =
        (stopFollowing || (position != null && !follow)) &&
        _isFollowing(camera);
    if (zoomParameter != null) {
      viewfinder.zoom = zoom;
    }
    if (follow) {
      camera.follow(component!, snap: true);
      // Otherwise a paused game would only start to follow it when it is
      // resumed, and the response would say that it doesn't.
      game.processLifecycleEvents();
    } else if (position != null) {
      // Otherwise the camera would go back to what it follows in the next
      // update.
      camera.stop();
      viewfinder.position = position;
    } else if (stoppedFollowing) {
      camera.stop();
    }
    // The bounds are usually applied in the next update, but the response has
    // to hold the position that the camera ends up at.
    for (final bounds
        in viewfinder.children.whereType<BoundedPositionBehavior>()) {
      if (bounds.isMounted) {
        bounds.update(0);
      }
    }

    // A paused game doesn't repaint by itself, so it is repainted here to show
    // the change.
    if (game.isPaused && game.isAttached) {
      game.renderBox.markNeedsPaint();
    }
    return ServiceExtensionResponse.result(
      json.encode({
        ..._toJson(camera),
        'stoppedFollowing': stoppedFollowing,
      }),
    );
  }

  /// Finds the component with the `id` or the `key` in [parameters], and the
  /// position of its `anchor` in the world.
  ({PositionComponent? component, Vector2? position, String? error})
  _findTarget(FlameGame game, Map<String, String> parameters) {
    final key = parameters['key'];
    final component = key != null
        ? game.findByKeyName<Component>(key)
        : findComponent<Component>(
            int.tryParse(parameters['id'] ?? ''),
            game: game,
          );
    final anchor = InputConnector.parseAnchor(parameters['anchor']);
    if (component is! PositionComponent || anchor == null) {
      return (
        component: null,
        position: null,
        error: anchor == null
            ? 'The anchor has to be a name like center, or two numbers '
                  'separated by a comma, got ${parameters['anchor']}.'
            : component != null
            ? 'The component ${component.runtimeType} ${component.hashCode} is '
                  'not a PositionComponent, so the camera cannot be moved to '
                  'it.'
            : key != null
            ? 'No component with the key $key was found.'
            : 'No component with the id ${parameters['id']} was found.',
      );
    }

    Vector2? position = Vector2(
      anchor.x * component.width,
      anchor.y * component.height,
    );
    for (final current in component.ancestors(includeSelf: true)) {
      if (current is World) {
        break;
      }
      if (current is CoordinateTransform) {
        position = (current as CoordinateTransform).localToParent(position!);
      }
      if (position == null) {
        return (
          component: null,
          position: null,
          error:
              'The component ${component.runtimeType} ${component.hashCode} '
              'has no position in the world.',
        );
      }
    }
    return (component: component, position: position, error: null);
  }

  /// Finds the camera that [reference] is the id or the name of the
  /// `ComponentKey` of, or the camera of the [game] if it is null.
  ///
  /// Returns an error message instead if there is no such camera, or if it
  /// doesn't show a world.
  static ({CameraComponent? camera, String? error}) findCamera(
    FlameGame game,
    String? reference,
  ) {
    final Component? component;
    if (reference == null) {
      component = game.camera;
    } else {
      final id = int.tryParse(reference);
      component = id == null
          ? game.findByKeyName<Component>(reference)
          : game.descendants().where((c) => c.hashCode == id).firstOrNull;
    }
    if (component is! CameraComponent) {
      return (
        camera: null,
        error: component == null
            ? 'No camera with the id or key $reference was found.'
            : 'The component $reference is not a CameraComponent, but a '
                  '${component.runtimeType}.',
      );
    }
    if (!component.isMounted || !(component.world?.isMounted ?? false)) {
      return (camera: null, error: 'The camera does not show a world.');
    }
    return (camera: component, error: null);
  }

  /// Finds the camera that shows [world], which is [FlameGame.camera] if it
  /// does, ignoring the cameras within the world itself, since they can only
  /// show it when another camera does.
  static CameraComponent? cameraOf(FlameGame game, World world) {
    bool showsWorld(CameraComponent camera) =>
        identical(camera.world, world) &&
        camera.isMounted &&
        !camera.ancestors().contains(world);

    if (showsWorld(game.camera)) {
      return game.camera;
    }
    return game
        .descendants()
        .whereType<CameraComponent>()
        .where(showsWorld)
        .firstOrNull;
  }

  static bool _isFollowing(CameraComponent camera) {
    // A stopped behavior is only removed in the next update.
    return camera.viewfinder.children.any(
      (child) => child is FollowBehavior && !child.isRemoving,
    );
  }

  static Map<String, Object?> _toJson(CameraComponent camera) {
    final viewfinder = camera.viewfinder;
    final visible = camera.visibleWorldRect;
    return {
      'id': camera.hashCode,
      'name': camera.runtimeType.toString(),
      'position': [viewfinder.position.x, viewfinder.position.y],
      'zoom': viewfinder.zoom,
      // Adding zero turns the negative zero of a level camera into zero.
      'angle': viewfinder.angle + 0.0,
      'visibleWorldRect': [
        visible.left,
        visible.top,
        visible.width,
        visible.height,
      ],
      'following': _isFollowing(camera),
    };
  }

  static ServiceExtensionResponse _invalidParams(String message) {
    return ServiceExtensionResponse.error(
      ServiceExtensionResponse.invalidParams,
      message,
    );
  }
}
