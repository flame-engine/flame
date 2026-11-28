import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/extensions.dart';
import 'package:flame/game.dart';
import 'package:flame_navigation/flame_navigation.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const bounds = Rect.fromLTWH(0, 0, 200, 100);

  /// A wall made of a hitbox, which the region bakes.
  PositionComponent wall(Vector2 position, Vector2 size) => PositionComponent(
    position: position,
    children: [RectangleHitbox(size: size)],
  );

  group('NavigationAgent', () {
    Future<(NavigationRegion, PositionComponent, NavigationAgent)> setUp(
      FlameGame game, {
      void Function()? onTargetReached,
    }) async {
      final region = NavigationRegion(
        bounds: bounds,
        cellSize: 10,
        sources: [HitboxNavigationSource(game.world)],
      );
      final agent = NavigationAgent(
        maxSpeed: 200,
        agentType: const NavigationAgentType(radius: 4),
        onTargetReached: onTargetReached,
      );
      final body = PositionComponent(
        position: Vector2(20, 50),
        children: [agent],
      );
      game.world.addAll([
        region,
        body,
        wall(Vector2(100, 0), Vector2(10, 80)),
      ]);
      await game.ready();
      return (region, body, agent);
    }

    void run(FlameGame game, NavigationAgent agent, {int frames = 200}) {
      for (var i = 0; i < frames && !agent.isFinished; i++) {
        game.update(1 / 60);
      }
    }

    testWithFlameGame('moves its parent to the target', (game) async {
      var reached = 0;
      final (_, body, agent) = await setUp(
        game,
        onTargetReached: () => reached++,
      );
      agent.target = Vector2(180, 50);
      expect(agent.isFinished, isFalse);

      run(game, agent);
      expect(agent.isFinished, isTrue);
      expect(agent.isTargetReachable, isTrue);
      expect(reached, 1);
      expect(body.position.distanceTo(Vector2(180, 50)), lessThan(2.1));
      expect(agent.desiredVelocity, Vector2.zero());
    });

    testWithFlameGame('only gives the desired velocity when it does not move '
        'by itself', (game) async {
      final (_, body, agent) = await setUp(game);
      agent
        ..autoMove = false
        ..target = Vector2(180, 50);
      game.update(1 / 60);
      expect(body.position, Vector2(20, 50));
      expect(agent.desiredVelocity.length, closeTo(200, 1e-3));
      expect(agent.nextWaypoint, isNotNull);
    });

    testWithFlameGame('finds a new path when the region is baked again', (
      game,
    ) async {
      final paths = <NavigationPath>[];
      final (region, _, agent) = await setUp(game);
      agent
        ..onPathChanged = paths.add
        ..target = Vector2(180, 50);
      game.update(1 / 60);
      expect(paths, hasLength(1));

      // Closes the gap under the wall.
      game.world.add(wall(Vector2(100, 80), Vector2(10, 20)));
      await game.ready();
      region.bake();
      for (var i = 0; i < 30; i++) {
        game.update(1 / 60);
      }
      expect(paths.length, greaterThan(1));
      expect(agent.isTargetReachable, isFalse);
    });

    testWithFlameGame('finds a new path when an obstacle is added', (
      game,
    ) async {
      final paths = <NavigationPath>[];
      final (_, _, agent) = await setUp(game);
      agent
        ..onPathChanged = paths.add
        ..target = Vector2(180, 50);
      game.update(1 / 60);
      expect(paths, hasLength(1));
      expect(agent.isTargetReachable, isTrue);

      // Closes the gap under the wall.
      game.world.add(
        NavigationObstacle.rectangle(
          position: Vector2(100, 80),
          size: Vector2(10, 20),
        ),
      );
      await game.ready();
      for (var i = 0; i < 30; i++) {
        game.update(1 / 60);
      }
      expect(paths.length, greaterThan(1));
      expect(agent.isTargetReachable, isFalse);
    });

    testWithFlameGame('stays at its target when the region is baked again', (
      game,
    ) async {
      var reached = 0;
      final paths = <NavigationPath>[];
      final (region, body, agent) = await setUp(
        game,
        onTargetReached: () => reached++,
      );
      agent
        ..onPathChanged = paths.add
        ..target = Vector2(60, 50);
      run(game, agent);
      expect(reached, 1);
      final searches = paths.length;

      region.bake();
      for (var i = 0; i < 30; i++) {
        game.update(1 / 60);
      }
      expect(reached, 1, reason: 'It did not reach its target again');
      expect(paths, hasLength(searches), reason: 'It did not search again');
      expect(agent.isFinished, isTrue);

      // Once it is moved away, it goes back to its target.
      body.position.setValues(20, 20);
      region.bake();
      game.update(1 / 60);
      expect(agent.isFinished, isFalse);
      run(game, agent);
      expect(reached, 2);
      expect(body.position.distanceTo(Vector2(60, 50)), lessThan(2.1));
    });

    testWithFlameGame('stops when the target is cleared', (game) async {
      final (_, body, agent) = await setUp(game);
      agent.target = Vector2(180, 50);
      game.update(1 / 60);
      agent.target = null;
      final position = body.position.clone();
      game.update(1 / 60);
      expect(body.position, position);
      expect(agent.isFinished, isTrue);
      expect(agent.nextWaypoint, isNull);
    });

    testWithFlameGame('goes to a new target right after reaching one', (
      game,
    ) async {
      var reached = 0;
      final (_, body, agent) = await setUp(
        game,
        onTargetReached: () => reached++,
      );
      agent.target = Vector2(40, 50);
      run(game, agent);
      expect(reached, 1);

      // Within the repath interval of the last search.
      agent.target = Vector2(40, 90);
      game.update(1 / 60);
      expect(reached, 1, reason: 'It did not reach the new target yet');
      expect(agent.isFinished, isFalse);

      run(game, agent);
      expect(reached, 2);
      expect(body.position.distanceTo(Vector2(40, 90)), lessThan(2.1));
    });

    testWithFlameGame('goes back to the same target after being moved', (
      game,
    ) async {
      var reached = 0;
      final (_, body, agent) = await setUp(
        game,
        onTargetReached: () => reached++,
      );
      final target = Vector2(60, 50);
      agent.target = target;
      run(game, agent);
      expect(reached, 1);

      // Setting the same target where it already is does nothing.
      agent.target = target;
      expect(agent.isFinished, isTrue);

      body.position.setValues(20, 20);
      agent.target = target;
      expect(agent.isFinished, isFalse);
      run(game, agent);
      expect(reached, 2);
      expect(body.position.distanceTo(target), lessThan(2.1));
    });

    testWithFlameGame('moves a parent that is nested in other components', (
      game,
    ) async {
      final region = NavigationRegion(bounds: bounds, cellSize: 10);
      final agent = NavigationAgent(maxSpeed: 200);
      // The body is at (20, 50) in the world, under a scaled and moved
      // component and a component without a position.
      final body = PositionComponent(
        position: Vector2(5, 20),
        children: [agent],
      );
      game.world.addAll([
        region,
        PositionComponent(
          position: Vector2(10, 10),
          scale: Vector2.all(2),
          children: [
            Component(children: [body]),
          ],
        ),
      ]);
      await game.ready();
      expect(body.absolutePosition, Vector2(20, 50));

      agent.target = Vector2(180, 50);
      run(game, agent);
      expect(agent.isFinished, isTrue);
      expect(body.absolutePosition.distanceTo(Vector2(180, 50)), lessThan(2.1));
    });

    testWithFlameGame('finds another region when its region is removed', (
      game,
    ) async {
      final first = NavigationRegion(bounds: bounds);
      game.world.add(first);
      final agent = NavigationAgent();
      game.world.add(PositionComponent(children: [agent]));
      await game.ready();
      game.update(0);
      expect(agent.currentRegion, first);

      final second = NavigationRegion(bounds: bounds);
      first.removeFromParent();
      game.world.add(second);
      await game.ready();
      game.update(0);
      expect(agent.currentRegion, second);
    });

    testWithFlameGame('is found from its parent while it is mounted', (
      game,
    ) async {
      final agent = NavigationAgent();
      final body = PositionComponent(children: [agent]);
      expect(NavigationAgent.of(body), isNull);

      game.world.add(body);
      await game.ready();
      expect(NavigationAgent.of(body), agent);

      agent.removeFromParent();
      await game.ready();
      expect(NavigationAgent.of(body), isNull);
    });
  });
}
