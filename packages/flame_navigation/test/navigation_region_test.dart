import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/extensions.dart';
import 'package:flame_navigation/flame_navigation.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const bounds = Rect.fromLTWH(0, 0, 200, 100);

  group('NavigationRegion', () {
    testWithFlameGame('bakes on the first update', (game) async {
      final world = game.world;
      final region = NavigationRegion(
        bounds: bounds,
        cellSize: 10,
        sources: [HitboxNavigationSource(world)],
      );
      world.addAll([
        region,
        PositionComponent(
          position: Vector2(100, 0),
          children: [RectangleHitbox(size: Vector2(10, 80))],
        ),
      ]);
      await game.ready();
      expect(region.isBaked, isFalse);

      game.update(0);
      expect(region.isBaked, isTrue);
      expect(region.revision, 1);
      final grid = region.grid;
      expect((grid.columns, grid.rows), (20, 10));
      expect(grid.areas[grid.indexOf(10, 0)], NavigationArea.blocked);
      expect(grid.areas[grid.indexOf(10, 9)], NavigationArea.walkable);

      final path = region.findPath(Vector2(50, 50), Vector2(150, 50));
      expect(path.isComplete, isTrue);
      // The path goes under the wall.
      expect(path.waypoints.any((point) => point.y > 80), isTrue);
    });

    testWithFlameGame('bakes when the grid is first needed', (game) async {
      final region = NavigationRegion(bounds: bounds, cellSize: 10);
      game.world.add(region);
      await game.ready();
      expect(region.isBaked, isFalse);

      final path = region.findPath(Vector2(10, 10), Vector2(190, 90));
      expect(path.isComplete, isTrue);
      expect(region.isBaked, isTrue);
      expect(region.revision, 1);

      // It is not baked again on the next update.
      game.update(0);
      expect(region.revision, 1);
    });

    testWithFlameGame('bakes again when asked to', (game) async {
      final world = game.world;
      final region = NavigationRegion(
        bounds: bounds,
        cellSize: 10,
        sources: [HitboxNavigationSource(world)],
        areaCosts: {2: 4},
      );
      world.add(region);
      await game.ready();
      game.update(0);
      final grid = region.grid;
      expect(grid.areas[grid.indexOf(10, 5)], NavigationArea.walkable);
      expect(grid.areaCosts[2], 4);

      world.add(
        PositionComponent(
          position: Vector2(100, 50),
          children: [RectangleHitbox(size: Vector2.all(10))],
        ),
      );
      await game.ready();
      region.bake();
      expect(region.revision, 2);
      expect(region.grid, isNot(same(grid)));
      expect(
        region.grid.areas[region.grid.indexOf(10, 5)],
        NavigationArea.blocked,
      );
    });

    testWithFlameGame('bakes again where it was marked dirty', (game) async {
      final world = game.world;
      final region = NavigationRegion(
        bounds: bounds,
        cellSize: 10,
        sources: [HitboxNavigationSource(world)],
      );
      final wall = PositionComponent(
        position: Vector2(100, 0),
        children: [RectangleHitbox(size: Vector2(10, 80))],
      );
      world.addAll([region, wall]);
      await game.ready();
      game.update(0);
      final grid = region.grid;
      expect(grid.areas[grid.indexOf(10, 0)], NavigationArea.blocked);
      expect(region.revision, 1);

      // Where the wall was, and where it is now.
      const before = Rect.fromLTWH(100, 0, 10, 80);
      wall.position.setValues(150, 20);
      const after = Rect.fromLTWH(150, 20, 10, 80);
      region
        ..markDirty(before)
        ..markDirty(after);
      expect(region.revision, 1, reason: 'It waits for the next update');

      game.update(0);
      expect(region.revision, 2);
      expect(region.grid, same(grid), reason: 'It is not baked from scratch');
      expect(grid.areas[grid.indexOf(10, 0)], NavigationArea.walkable);
      expect(grid.areas[grid.indexOf(15, 5)], NavigationArea.blocked);

      // Nothing is baked again when nothing was marked.
      game.update(0);
      expect(region.revision, 2);
    });

    testWithFlameGame('bakes the dirty parts like the whole grid', (
      game,
    ) async {
      final world = game.world;
      final region = NavigationRegion(
        bounds: bounds,
        cellSize: 5,
        maxClearanceCells: 4,
        sources: [HitboxNavigationSource(world)],
      );
      world.add(region);
      await game.ready();
      game.update(0);

      // Overlapping and separate rectangles, marked in the same update.
      const rects = [
        Rect.fromLTWH(20, 20, 30, 20),
        Rect.fromLTWH(40, 30, 30, 30),
        Rect.fromLTWH(60, 50, 20, 20),
        Rect.fromLTWH(150, 10, 20, 70),
      ];
      for (final rect in rects) {
        world.add(
          PositionComponent(
            position: Vector2(rect.left, rect.top),
            children: [RectangleHitbox(size: Vector2(rect.width, rect.height))],
          ),
        );
      }
      await game.ready();
      rects.forEach(region.markDirty);
      game.update(0);
      expect(region.revision, 2);

      final expected = NavigationBaker.bakeGrid(
        bounds: bounds,
        cellSize: 5,
        maxClearanceCells: 4,
        shapes: region.bakedShapes,
      );
      expect(region.grid.areas, expected.areas);
      expect(region.grid.clearance, expected.clearance);
    });

    testWithFlameGame('ignores what is marked dirty before it is baked or '
        'outside of it', (game) async {
      final region = NavigationRegion(bounds: bounds, cellSize: 10)
        ..markDirty(const Rect.fromLTWH(0, 0, 50, 50));
      game.world.add(region);
      await game.ready();
      game.update(0);
      expect(region.revision, 1);

      region.markDirty(const Rect.fromLTWH(300, 300, 50, 50));
      game.update(0);
      expect(region.revision, 1);
    });

    testWithFlameGame('finds the region of a component', (game) async {
      final left = NavigationRegion(bounds: const Rect.fromLTWH(0, 0, 50, 50));
      final right = NavigationRegion(
        bounds: const Rect.fromLTWH(100, 0, 50, 50),
      );
      final child = Component();
      final nested = NavigationRegion(bounds: bounds, children: [child]);
      game.world.addAll([left, right, nested]);
      await game.ready();
      final component = Component();
      game.world.add(component);
      await game.ready();

      expect(NavigationRegion.of(child), nested);
      expect(NavigationRegion.of(component, position: Vector2(120, 10)), right);
      expect(NavigationRegion.of(component), left);
    });

    testWithFlameGame('finds no region when there is none', (game) async {
      final component = Component();
      game.world.add(component);
      await game.ready();
      expect(NavigationRegion.of(component), isNull);
      expect(NavigationRegion.of(Component()), isNull);
    });
  });
}
