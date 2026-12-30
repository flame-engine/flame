import 'dart:convert';

import 'package:flame/camera.dart';
import 'package:flame/components.dart';
import 'package:flame/experimental.dart';
import 'package:flame/game.dart';
import 'package:flame/src/devtools/connectors/camera_connector.dart';
import 'package:flame/src/devtools/dev_tools_service.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<(Map<String, dynamic>?, String?)> call(
    FlameGame game,
    String extension, [
    Map<String, String> parameters = const {},
  ]) async {
    final response = await DevToolsService.instance.connectors
        .whereType<CameraConnector>()
        .single
        .gameExtensions['ext.flame_devtools.$extension']!(game, parameters);
    final result = response.result;
    return (
      result == null ? null : json.decode(result) as Map<String, dynamic>,
      response.errorDetail,
    );
  }

  Future<Map<String, dynamic>> set(
    FlameGame game,
    Map<String, String> parameters,
  ) async {
    final (result, error) = await call(game, 'setCamera', parameters);
    expect(error, isNull);
    return result!;
  }

  Future<Map<String, dynamic>> follow(
    FlameGame game,
    Map<String, String> parameters,
  ) async {
    final (result, error) = await call(game, 'followComponent', parameters);
    expect(error, isNull);
    return result!;
  }

  Future<String?> errorOf(
    FlameGame game,
    Map<String, String> parameters,
  ) async {
    final (result, error) = await call(game, 'setCamera', parameters);
    expect(result, isNull);
    return error;
  }

  group('CameraConnector', () {
    testWithFlameGame('reads the camera', (game) async {
      game.camera.viewfinder
        ..position = Vector2(100, 50)
        ..zoom = 2;

      final (result, _) = await call(game, 'getCamera');

      expect(result, {
        'id': game.camera.hashCode,
        'name': 'CameraComponent',
        'position': [100, 50],
        'zoom': 2,
        'angle': 0,
        'visibleWorldRect': [-100, -100, 400, 300],
        'following': false,
      });
    });

    testWithFlameGame('sets the position and the zoom', (game) async {
      final result = await set(game, {'x': '300', 'y': '-20', 'zoom': '4'});

      expect(result['position'], [300, -20]);
      expect(result['zoom'], 4);
      expect(result['stoppedFollowing'], isFalse);
      game.update(1);
      expect(game.camera.viewfinder.position, Vector2(300, -20));

      await set(game, {'zoom': '0.5'});
      expect(game.camera.viewfinder.position, Vector2(300, -20));
      expect(game.camera.viewfinder.zoom, 0.5);
    });

    testWithFlameGame('moves to a component in another component', (
      game,
    ) async {
      final child = PositionComponent(
        key: ComponentKey.named('child'),
        position: Vector2(10, 20),
        size: Vector2.all(10),
      );
      await game.world.ensureAdd(
        PositionComponent(position: Vector2(1000, 1000), children: [child]),
      );

      final byKey = await set(game, {'key': 'child'});
      expect(byKey['position'], [1015, 1025]);
      final byId = await set(game, {
        'id': '${child.hashCode}',
        'anchor': 'topLeft',
      });
      expect(byId['position'], [1010, 1020]);
    });

    testWithFlameGame('stops following a target that was just set', (
      game,
    ) async {
      final target = PositionComponent(position: Vector2(500, 0));
      await game.world.ensureAdd(target);
      game.pauseEngine();
      game.camera.follow(target);

      final moved = await set(game, {'x': '1', 'y': '2'});
      expect(moved['stoppedFollowing'], isTrue);
      expect(moved['following'], isFalse);
      // The game is still paused, so the behavior has not been removed yet.
      expect((await call(game, 'getCamera')).$1!['following'], isFalse);

      game.update(0);
      expect(game.camera.viewfinder.position, Vector2(1, 2));
    });

    testWithFlameGame('stops following when it is moved', (game) async {
      final target = PositionComponent(position: Vector2(500, 0));
      await game.world.ensureAdd(target);
      game.camera.follow(target);
      game.update(0);
      expect((await call(game, 'getCamera')).$1!['following'], isTrue);

      final zoomed = await set(game, {'zoom': '2'});
      expect(zoomed['stoppedFollowing'], isFalse);
      expect(zoomed['following'], isTrue);

      final moved = await set(game, {'x': '1', 'y': '2'});
      expect(moved['stoppedFollowing'], isTrue);
      expect(moved['following'], isFalse);
      game.update(1);
      expect(game.camera.viewfinder.position, Vector2(1, 2));
    });

    testWithFlameGame('follows a component', (game) async {
      final child = PositionComponent(
        key: ComponentKey.named('child'),
        position: Vector2(10, 20),
        size: Vector2.all(10),
      );
      final parent = PositionComponent(
        position: Vector2(1000, 1000),
        children: [child],
      );
      final other = PositionComponent(position: Vector2(-5, 5));
      await game.world.ensureAddAll([parent, other]);
      game.camera.setBounds(Rectangle.fromLTRB(-2000, -2000, 2000, 2000));
      await game.ready();

      final result = await follow(game, {'key': 'child', 'zoom': '2'});
      expect(result['position'], [1010, 1020]);
      expect(result['zoom'], 2);
      expect(result['following'], isTrue);
      expect(result['stoppedFollowing'], isFalse);

      parent.position = Vector2(500, 1990);
      game.update(1);
      expect(game.camera.viewfinder.position, Vector2(510, 2000));

      // Following another component replaces the first one.
      final replaced = await follow(game, {'id': '${other.hashCode}'});
      expect(replaced['position'], [-5, 5]);
      expect(replaced['following'], isTrue);
      expect(replaced['stoppedFollowing'], isFalse);
      parent.position = Vector2.zero();
      game.update(1);
      expect(game.camera.viewfinder.position, Vector2(-5, 5));
      expect(
        game.camera.viewfinder.children.whereType<FollowBehavior>(),
        hasLength(1),
      );
    });

    testWithFlameGame('follows and stops while the game is paused', (
      game,
    ) async {
      final target = PositionComponent(position: Vector2(500, 0));
      await game.world.ensureAdd(target);
      game.pauseEngine();

      final followed = await follow(game, {'id': '${target.hashCode}'});
      expect(followed['position'], [500, 0]);
      expect(followed['following'], isTrue);
      expect((await call(game, 'getCamera')).$1!['following'], isTrue);

      final (stopped, _) = await call(game, 'stopFollowing', {'zoom': '3'});
      expect(stopped!['position'], [500, 0]);
      expect(stopped['zoom'], 3);
      expect(stopped['following'], isFalse);
      expect(stopped['stoppedFollowing'], isTrue);
      target.position = Vector2.zero();
      game.update(1);
      expect(game.camera.viewfinder.position, Vector2(500, 0));

      final (again, _) = await call(game, 'stopFollowing');
      expect(again!['stoppedFollowing'], isFalse);
    });

    testWithFlameGame('stops following what the game just followed', (
      game,
    ) async {
      final target = PositionComponent(position: Vector2(500, 0));
      await game.world.ensureAdd(target);
      game.pauseEngine();
      game.camera.follow(target);

      final (stopped, _) = await call(game, 'stopFollowing');
      expect(stopped!['stoppedFollowing'], isTrue);
      game.update(1);
      expect(game.camera.viewfinder.position, Vector2.zero());
    });

    testWithFlameGame('follows with the camera of the world', (game) async {
      final component = PositionComponent(position: Vector2(7, 8));
      final world = World(children: [component]);
      final camera = CameraComponent(
        world: world,
        key: ComponentKey.named('minimap'),
      );
      final inWorld = PositionComponent();
      await game.world.ensureAdd(inWorld);
      await game.ensureAddAll([world, camera]);

      final result = await follow(game, {'id': '${component.hashCode}'});
      expect(result['id'], camera.hashCode);
      expect((await call(game, 'getCamera')).$1!['following'], isFalse);

      final (_, error) = await call(game, 'followComponent', {
        'camera': 'minimap',
        'id': '${inWorld.hashCode}',
      });
      expect(error, contains('not in the world'));

      final (stopped, _) = await call(game, 'stopFollowing', {
        'camera': 'minimap',
      });
      expect(stopped!['id'], camera.hashCode);
      expect(stopped['stoppedFollowing'], isTrue);
    });

    testWithFlameGame('keeps following after an invalid request', (
      game,
    ) async {
      final target = PositionComponent();
      final inWorld = Component();
      await game.world.ensureAddAll([target, inWorld]);
      await follow(game, {'id': '${target.hashCode}'});

      for (final (parameters, message) in [
        (<String, String>{}, 'id or key parameter is required'),
        ({'key': 'x'}, 'No component with the key x'),
        ({'id': '${inWorld.hashCode}'}, 'not a PositionComponent'),
        ({'id': '${target.hashCode}', 'zoom': '0'}, 'positive number'),
      ]) {
        final (result, error) = await call(game, 'followComponent', parameters);
        expect(result, isNull);
        expect(error, contains(message));
      }
      expect((await call(game, 'getCamera')).$1!['following'], isTrue);
    });

    testWithFlameGame('reports the position within the bounds', (game) async {
      game.camera.setBounds(Rectangle.fromLTRB(0, 0, 100, 100));
      await game.ready();

      final result = await set(game, {'x': '500', 'y': '50'});

      expect(result['position'], [100, 50]);
    });

    testWithFlameGame('uses the camera of the world of the component', (
      game,
    ) async {
      final component = PositionComponent(position: Vector2(7, 8));
      final world = World(children: [component]);
      final camera = CameraComponent(
        world: world,
        key: ComponentKey.named('minimap'),
      );
      await game.ensureAddAll([world, camera]);

      final result = await set(game, {'id': '${component.hashCode}'});
      expect(result['id'], camera.hashCode);
      expect(camera.viewfinder.position, Vector2(7, 8));
      expect(game.camera.viewfinder.position, Vector2.zero());

      await set(game, {'camera': 'minimap', 'zoom': '3'});
      await set(game, {'camera': '${camera.hashCode}', 'x': '1', 'y': '1'});
      expect(camera.viewfinder.zoom, 3);
      expect(camera.viewfinder.position, Vector2(1, 1));

      expect(
        await errorOf(game, {
          'camera': '${game.camera.hashCode}',
          'id': '${component.hashCode}',
        }),
        contains('not in the world'),
      );
    });

    testWithFlameGame('reports invalid requests', (game) async {
      final onGame = PositionComponent();
      final inWorld = Component();
      await game.ensureAdd(onGame);
      await game.world.ensureAdd(inWorld);

      Future<void> expectError(
        Map<String, String> parameters,
        String message,
      ) async {
        expect(await errorOf(game, parameters), contains(message));
      }

      await expectError({'zoom': '0'}, 'positive number');
      await expectError({'x': '1'}, 'have to be numbers');
      await expectError({'camera': 'x', 'zoom': '1'}, 'No camera');
      await expectError(
        {'camera': '${onGame.hashCode}', 'zoom': '1'},
        'not a CameraComponent',
      );
      await expectError({'id': '1'}, 'No component with the id 1');
      await expectError({'key': 'x'}, 'No component with the key x');
      await expectError({'id': '${onGame.hashCode}'}, 'not in the world');
      await expectError(
        {'id': '${inWorld.hashCode}'},
        'not a PositionComponent',
      );
      await expectError(
        {'id': '${onGame.hashCode}', 'anchor': 'x'},
        'The anchor has to be',
      );
      expect(game.camera.viewfinder.zoom, 1);
    });
  });
}
