import 'dart:async';
import 'dart:convert';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame/src/devtools/connectors/camera_connector.dart';
import 'package:flame/src/devtools/connectors/component_tree_connector.dart';
import 'package:flame/src/devtools/connectors/input_connector.dart';
import 'package:flame/src/devtools/dev_tools_service.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

class _PendingLoadComponent() extends Component {
  @override
  Future<void> onLoad() => Completer<void>().future;
}

class _KeyImplementation() implements ComponentKey;

void main() {
  Future<(Map<String, dynamic>?, String?)> call(
    FlameGame game,
    String extension, [
    Map<String, String> parameters = const {},
  ]) async {
    final response = await DevToolsService.instance.connectors
        .whereType<ComponentTreeConnector>()
        .single
        .gameExtensions['ext.flame_devtools.$extension']!(game, parameters);
    final result = response.result;
    return (
      result == null ? null : json.decode(result) as Map<String, dynamic>,
      response.errorDetail,
    );
  }

  group('getComponentTree', () {
    testWithFlameGame('reports the names of the keys', (game) async {
      await game.world.ensureAddAll([
        Component(key: ComponentKey.named('player')),
        Component(key: ComponentKey.unique()),
        Component(key: _KeyImplementation()),
        Component(),
      ]);

      final (result, _) = await call(game, 'getComponentTree');
      final tree = result!['component_tree'] as Map<String, dynamic>;
      expect(tree, containsPair('key', null));
      final node = ComponentTreeNode.fromJson(tree);
      final world = node.children.singleWhere(
        (child) => child.id == game.world.hashCode,
      );
      expect(world.children.map((child) => child.key), [
        'player',
        null,
        null,
        null,
      ]);
    });
  });

  group('getComponentInfo', () {
    testWithFlameGame('finds a component by its id or key', (game) async {
      final component = Component(key: ComponentKey.named('player'));
      await game.world.ensureAdd(component);

      final (byKey, _) = await call(game, 'getComponentInfo', {
        'key': 'player',
      });
      expect(byKey, containsPair('id', component.hashCode));
      expect(byKey, containsPair('key', 'player'));
      final (byId, _) = await call(game, 'getComponentInfo', {
        'id': '${component.hashCode}',
      });
      expect(byId, byKey);

      final (withoutKey, _) = await call(game, 'getComponentInfo', {
        'id': '${game.world.hashCode}',
      });
      expect(withoutKey, containsPair('key', null));
    });

    testWithFlameGame('finds a component of a nested game by key', (
      game,
    ) async {
      final nested = FlameGame();
      final component = Component(key: ComponentKey.named('player'));
      nested.world.add(component);
      game.world.add(nested);
      for (var i = 0; i < 5; i++) {
        game.update(0);
        await Future<void>.delayed(Duration.zero);
      }
      expect(component.isMounted, isTrue);
      expect(game.findByKeyName('player'), isNull);

      final (result, _) = await call(game, 'getComponentInfo', {
        'key': 'player',
      });
      expect(result, containsPair('id', component.hashCode));
    });

    testWithFlameGame('finds the same component as the input and the camera', (
      game,
    ) async {
      final component = PositionComponent(
        key: ComponentKey.named('player'),
        size: Vector2.all(10),
      );
      final camera = CameraComponent(
        world: game.world,
        key: ComponentKey.named('minimap'),
      );
      await game.world.ensureAdd(component);
      await game.ensureAdd(camera);

      final connectors = DevToolsService.instance.connectors;
      final canvasPosition =
          await connectors
              .whereType<InputConnector>()
              .single
              .gameExtensions['ext.flame_devtools.getComponentCanvasPosition']!(
            game,
            {'key': 'player'},
          );
      expect(
        json.decode(canvasPosition.result!),
        containsPair('id', component.hashCode),
      );
      expect(CameraConnector.findCamera(game, 'minimap').camera, camera);
    });

    testWithFlameGame('fails for unknown ids and keys', (game) async {
      final component = Component(key: ComponentKey.named('player'));
      await game.world.ensureAdd(component);
      component.removeFromParent();
      await game.ready();

      final (_, keyError) = await call(game, 'getComponentInfo', {
        'key': 'player',
      });
      expect(keyError, contains('No component with the key player was found.'));
      final (_, idError) = await call(game, 'getComponentInfo', {'id': '1'});
      expect(idError, contains('No component with the id 1 was found.'));
    });
  });

  group('lifecycleState', () {
    test('reports Detached for a component that was never added', () {
      expect(lifecycleState(Component()), 'Detached');
    });

    testWithFlameGame('reports Loading while the component loads', (
      game,
    ) async {
      final component = _PendingLoadComponent();
      game.add(component);
      game.update(0);
      expect(lifecycleState(component), 'Loading');
    });

    testWithFlameGame('reports Mounted for a component in the game', (
      game,
    ) async {
      final component = Component();
      await game.ensureAdd(component);
      expect(lifecycleState(component), 'Mounted');
    });

    testWithFlameGame('reports Removing for a component being removed', (
      game,
    ) async {
      final component = Component();
      await game.ensureAdd(component);
      component.removeFromParent();
      expect(lifecycleState(component), 'Removing');
    });

    testWithFlameGame('reports Loaded for a component that was removed', (
      game,
    ) async {
      final component = Component();
      await game.ensureAdd(component);
      component.removeFromParent();
      await game.ready();
      expect(lifecycleState(component), 'Loaded');
    });
  });
}
