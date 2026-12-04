import 'dart:math';

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/extensions.dart';
import 'package:flame_navigation/flame_navigation.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const bounds = Rect.fromLTWH(0, 0, 200, 100);

  group('NavigationObstacle', () {
    testWithFlameGame('is baked where it is, and where it moves to', (
      game,
    ) async {
      final region = NavigationRegion(bounds: bounds, cellSize: 10);
      final obstacle = NavigationObstacle.rectangle(
        position: Vector2(20, 20),
        size: Vector2(20, 20),
      );
      game.world.addAll([region, obstacle]);
      await game.ready();
      game.update(0);
      final grid = region.grid;
      expect(region.obstacles, [obstacle]);
      expect(grid.areas[grid.indexOf(2, 2)], NavigationArea.blocked);
      final revision = region.revision;

      obstacle.position.setValues(120, 50);
      game.update(0);
      expect(region.revision, greaterThan(revision));
      expect(grid.areas[grid.indexOf(2, 2)], NavigationArea.walkable);
      expect(grid.areas[grid.indexOf(12, 5)], NavigationArea.blocked);

      obstacle.removeFromParent();
      await game.ready();
      game.update(0);
      expect(grid.areas[grid.indexOf(12, 5)], NavigationArea.walkable);
      expect(region.obstacles, isEmpty);
    });

    testWithFlameGame('leaves nothing behind when it has a hitbox', (
      game,
    ) async {
      // A crate with a hitbox for collisions, in a world where the hitboxes
      // are baked too.
      final region = NavigationRegion(
        bounds: bounds,
        cellSize: 10,
        sources: [HitboxNavigationSource(game.world)],
      );
      final obstacle = NavigationObstacle.rectangle(
        position: Vector2(20, 20),
        size: Vector2(20, 20),
        children: [RectangleHitbox()],
      );
      game.world.addAll([region, obstacle]);
      await game.ready();
      game.update(0);
      final grid = region.grid;
      expect(grid.areas[grid.indexOf(2, 2)], NavigationArea.blocked);

      obstacle.position.setValues(120, 50);
      game.update(0);
      expect(grid.areas[grid.indexOf(2, 2)], NavigationArea.walkable);
      expect(grid.areas[grid.indexOf(12, 5)], NavigationArea.blocked);
    });

    testWithFlameGame('is baked again when it is flipped', (game) async {
      // A triangle over the top-left half of the cells from (9, 4) to
      // (10, 5). Flipping it keeps its bounds and its angle, but moves it to
      // the top-right half.
      final region = NavigationRegion(bounds: bounds, cellSize: 10);
      final obstacle = NavigationObstacle.polygon(
        [Vector2.zero(), Vector2(20, 0), Vector2(0, 20)],
        position: Vector2(100, 50),
        anchor: Anchor.center,
      );
      game.world.addAll([region, obstacle]);
      await game.ready();
      game.update(0);
      final grid = region.grid;
      expect(grid.areas[grid.indexOf(9, 5)], NavigationArea.blocked);
      expect(grid.areas[grid.indexOf(10, 5)], NavigationArea.walkable);

      obstacle.flipHorizontally();
      game.update(0);
      expect(grid.areas[grid.indexOf(9, 5)], NavigationArea.walkable);
      expect(grid.areas[grid.indexOf(10, 5)], NavigationArea.blocked);
    });

    testWithFlameGame('stays where it was baked when it does not carve', (
      game,
    ) async {
      final region = NavigationRegion(bounds: bounds, cellSize: 10);
      final obstacle = NavigationObstacle.rectangle(
        position: Vector2(20, 20),
        size: Vector2(20, 20),
        carve: false,
      );
      game.world.addAll([region, obstacle]);
      await game.ready();
      game.update(0);

      obstacle.position.setValues(120, 50);
      game.update(0);
      // Even when the part where it is now is baked again, or all of it.
      region.markDirty(const Rect.fromLTWH(100, 40, 60, 40));
      game.update(0);
      region.bake();
      final grid = region.grid;
      expect(grid.areas[grid.indexOf(2, 2)], NavigationArea.blocked);
      expect(grid.areas[grid.indexOf(12, 5)], NavigationArea.walkable);

      // It is baked again where it is when it starts carving.
      obstacle.carve = true;
      game.update(0);
      expect(grid.areas[grid.indexOf(2, 2)], NavigationArea.walkable);
      expect(grid.areas[grid.indexOf(12, 5)], NavigationArea.blocked);
    });

    testWithFlameGame('has the shapes of its form', (game) async {
      final rectangle = NavigationObstacle.rectangle(
        position: Vector2(50, 50),
        size: Vector2(20, 10),
        angle: pi / 2,
      );
      final polygon = NavigationObstacle.polygon(
        [Vector2(0, 0), Vector2(10, 0), Vector2(0, 10)],
        position: Vector2(100, 10),
      );
      final circle = NavigationObstacle.circle(
        radius: 5,
        position: Vector2(150, 10),
        scale: Vector2(-2, 1),
      );
      game.world.addAll([rectangle, polygon, circle]);
      await game.ready();

      final rotated = rectangle.shapes().single as NavigationPolygon;
      final box = rotated.bounds;
      expect(box.left, closeTo(40, 1e-4));
      expect(box.right, closeTo(50, 1e-4));
      expect(box.top, closeTo(50, 1e-4));
      expect(box.bottom, closeTo(70, 1e-4));

      final triangle = polygon.shapes().single as NavigationPolygon;
      expect(triangle.vertices, [
        Vector2(100, 10),
        Vector2(110, 10),
        Vector2(100, 20),
      ]);

      // Flipped and stretched, so the circle covers the longest axis.
      final round = circle.shapes().single as NavigationCircle;
      expect(round.center, Vector2(140, 15));
      expect(round.radius, 10);
    });

    testWithFlameGame('covers a circle that is stretched, turned, then '
        'stretched again', (game) async {
      final circle = NavigationObstacle.circle(
        radius: 1,
        scale: Vector2(1, 3),
        angle: pi / 2,
        anchor: Anchor.center,
      );
      game.world.add(
        PositionComponent(scale: Vector2(3, 1), children: [circle]),
      );
      await game.ready();

      final round = circle.shapes().single as NavigationCircle;
      expect(round.radius, closeTo(9, 1e-6));
    });

    testWithFlameGame('can be an area instead of an obstacle', (game) async {
      final region = NavigationRegion(bounds: bounds, cellSize: 10);
      game.world.addAll([
        region,
        NavigationObstacle.rectangle(
          position: Vector2(20, 20),
          size: Vector2(20, 20),
          area: 3,
        ),
      ]);
      await game.ready();
      game.update(0);
      final grid = region.grid;
      expect(grid.areas[grid.indexOf(2, 2)], 3);
    });

    testWithFlameGame('belongs to the region that it is in', (game) async {
      final left = NavigationRegion(
        bounds: const Rect.fromLTWH(0, 0, 100, 100),
      );
      final right = NavigationRegion(
        bounds: const Rect.fromLTWH(100, 0, 100, 100),
      );
      final obstacle = NavigationObstacle.rectangle(
        position: Vector2(150, 50),
        size: Vector2.all(10),
      );
      game.world.addAll([left, right, obstacle]);
      await game.ready();
      expect(right.obstacles, [obstacle]);
      expect(left.obstacles, isEmpty);
    });

    testWithFlameGame('moves to the region that it is moved into', (
      game,
    ) async {
      final left = NavigationRegion(
        bounds: const Rect.fromLTWH(0, 0, 100, 100),
        cellSize: 10,
      );
      final right = NavigationRegion(
        bounds: const Rect.fromLTWH(200, 0, 100, 100),
        cellSize: 10,
      );
      final obstacle = NavigationObstacle.rectangle(
        position: Vector2(40, 40),
        size: Vector2(20, 20),
      );
      game.world.addAll([left, right, obstacle]);
      await game.ready();
      game.update(0);
      expect(left.obstacles, [obstacle]);
      expect(left.grid.areas[left.grid.indexOf(4, 4)], NavigationArea.blocked);

      obstacle.position.setValues(240, 40);
      game.update(0);
      game.update(0);
      expect(left.obstacles, isEmpty);
      expect(right.obstacles, [obstacle]);
      expect(left.grid.areas[left.grid.indexOf(4, 4)], NavigationArea.walkable);
      expect(
        right.grid.areas[right.grid.indexOf(4, 4)],
        NavigationArea.blocked,
      );
    });

    testWithFlameGame('finds a region that is added later or replaced', (
      game,
    ) async {
      final obstacle = NavigationObstacle.rectangle(
        position: Vector2(20, 20),
        size: Vector2.all(20),
      );
      game.world.add(obstacle);
      await game.ready();
      game.update(0);

      final first = NavigationRegion(bounds: bounds, cellSize: 10);
      game.world.add(first);
      await game.ready();
      game.update(0);
      expect(first.obstacles, [obstacle]);
      expect(
        first.grid.areas[first.grid.indexOf(2, 2)],
        NavigationArea.blocked,
      );

      final second = NavigationRegion(bounds: bounds, cellSize: 10);
      first.removeFromParent();
      game.world.add(second);
      await game.ready();
      game.update(0);
      game.update(0);
      expect(second.obstacles, [obstacle]);
      expect(
        second.grid.areas[second.grid.indexOf(2, 2)],
        NavigationArea.blocked,
      );
    });
  });
}
