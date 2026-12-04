import 'package:flame/components.dart';
import 'package:flame/extensions.dart';
import 'package:flame/game.dart';
import 'package:flame_navigation/flame_navigation.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

Future<NavigationRegion> _buildScene(
  FlameGame game,
  Set<NavigationDebugFlag> flags, {
  NavigationAgentType? clearanceAgentType,
  bool withAgent = true,
}) async {
  final region = NavigationRegion(
    bounds: const Rect.fromLTWH(10, 10, 180, 100),
    cellSize: 10,
    sources: [
      ShapesNavigationSource([
        NavigationPolygon.rect(const Rect.fromLTWH(80, 10, 10, 70)),
        NavigationCircle(Vector2(140, 70), 12),
        NavigationPolygon.rect(const Rect.fromLTWH(10, 80, 60, 30), area: 1),
        NavigationPolygon.rect(const Rect.fromLTWH(120, 10, 70, 20), area: 2),
      ]),
    ],
    debug: NavigationDebug(
      flags: flags,
      clearanceAgentType: clearanceAgentType,
    ),
  )..debugMode = true;
  game.add(region);
  final agent = NavigationAgent(agentType: const NavigationAgentType(radius: 6))
    ..debugMode = true;
  if (withAgent) {
    game.add(PositionComponent(position: Vector2(30, 40), children: [agent]));
  }
  await game.ready();
  if (withAgent) {
    agent.target = Vector2(170, 50);
  }
  game.update(0);
  game.update(0.05);
  return region;
}

void main() {
  group('NavigationDebug', () {
    test('draws the default flags unless told otherwise', () {
      final debug = NavigationDebug();
      expect(debug.flags, NavigationDebug.defaultFlags);
      expect(debug.has(NavigationDebugFlag.blocked), isTrue);
      expect(debug.has(NavigationDebugFlag.grid), isFalse);

      final custom = NavigationDebug(flags: {NavigationDebugFlag.grid});
      expect(custom.has(NavigationDebugFlag.grid), isTrue);
      expect(custom.has(NavigationDebugFlag.blocked), isFalse);
    });

    test('has every flag in all the flags', () {
      expect(NavigationDebug.allFlags, NavigationDebugFlag.values.toSet());
    });

    test('keeps its own copy of the flags', () {
      final flags = {NavigationDebugFlag.bounds};
      final debug = NavigationDebug(flags: flags);
      flags.add(NavigationDebugFlag.grid);
      expect(debug.has(NavigationDebugFlag.grid), isFalse);

      // The flags can be changed afterwards, even the default ones.
      final defaults = NavigationDebug()..flags.add(NavigationDebugFlag.grid);
      expect(defaults.has(NavigationDebugFlag.grid), isTrue);
      expect(
        NavigationDebug.defaultFlags,
        isNot(contains(NavigationDebugFlag.grid)),
      );
    });

    test('gives each area a different color', () {
      final debug = NavigationDebug();
      final colors = {
        for (var area = 0; area < NavigationArea.count; area++)
          debug.areaColor(area),
      };
      expect(colors, hasLength(NavigationArea.count));
      for (final color in colors) {
        // See-through, so the world can be seen under the areas.
        expect(color.a, lessThan(1));
      }
    });

    test('changes the cache key when what is drawn changes', () {
      final debug = NavigationDebug();
      final key = debug.cacheKey;
      expect(NavigationDebug().cacheKey, key);

      debug.flags.add(NavigationDebugFlag.grid);
      expect(debug.cacheKey, isNot(key));
      debug.flags.remove(NavigationDebugFlag.grid);
      expect(debug.cacheKey, key);

      debug.clearanceAgentType = const NavigationAgentType(radius: 4);
      expect(debug.cacheKey, isNot(key));
      debug.clearanceAgentType = null;
      expect(debug.cacheKey, key);

      // The colors of the heat map are in the cached picture too.
      debug.clearanceNearColor = const Color(0xFFFF0000);
      expect(debug.cacheKey, isNot(key));
      debug.clearanceNearColor = NavigationDebug().clearanceNearColor;
      debug.clearanceFarColor = const Color(0xFF0000FF);
      expect(debug.cacheKey, isNot(key));
    });
  });

  group('Debug drawing', () {
    testGolden(
      'draws the default flags',
      (game, tester) => _buildScene(game, NavigationDebug.defaultFlags),
      size: Vector2(200, 120),
      goldenFile: '_goldens/navigation_debug_default.png',
    );

    testGolden(
      'draws the cells without lines between them when scaled',
      (game, tester) async {
        // At this scale the cells are 10.4 pixels wide, so their sides are
        // between pixels, where see-through cells that are drawn one by one
        // would show lines between them where their blended edges overlap.
        final region = NavigationRegion(
          bounds: const Rect.fromLTWH(0, 0, 80, 48),
          cellSize: 8,
          sources: [
            ShapesNavigationSource([
              NavigationPolygon.rect(
                const Rect.fromLTWH(8, 8, 40, 32),
                area: 1,
              ),
              NavigationPolygon.rect(const Rect.fromLTWH(56, 8, 16, 32)),
            ]),
          ],
          debug: NavigationDebug(
            flags: {NavigationDebugFlag.areas, NavigationDebugFlag.blocked},
          ),
        )..debugMode = true;
        game.add(
          PositionComponent(scale: Vector2.all(1.3), children: [region]),
        );
        await game.ready();
        game.update(0);
      },
      size: Vector2(104, 63),
      goldenFile: '_goldens/navigation_debug_scaled.png',
    );

    testGolden(
      'flashes the parts that were baked again',
      (game, tester) async {
        final region = NavigationRegion(
          bounds: const Rect.fromLTWH(10, 10, 180, 100),
          cellSize: 10,
          debug: NavigationDebug(
            flags: {
              NavigationDebugFlag.bounds,
              NavigationDebugFlag.dirtyRegions,
            },
          ),
        )..debugMode = true;
        game.add(region);
        await game.ready();
        game.update(0);
        region
          ..markDirty(const Rect.fromLTWH(30, 30, 40, 40))
          ..markDirty(const Rect.fromLTWH(60, 50, 40, 40))
          ..markDirty(const Rect.fromLTWH(130, 40, 30, 30));
        // Halfway through the flash, so it is half faded.
        game.update(0.25);
      },
      size: Vector2(200, 120),
      goldenFile: '_goldens/navigation_debug_dirty.png',
    );

    testGolden(
      'draws all the flags',
      (game, tester) => _buildScene(game, NavigationDebug.allFlags),
      size: Vector2(200, 120),
      goldenFile: '_goldens/navigation_debug_all.png',
    );

    testGolden(
      'draws where an agent type does not fit',
      (game, tester) => _buildScene(
        game,
        {NavigationDebugFlag.bounds, NavigationDebugFlag.clearance},
        clearanceAgentType: const NavigationAgentType(radius: 12),
        withAgent: false,
      ),
      size: Vector2(200, 120),
      goldenFile: '_goldens/navigation_debug_clearance.png',
    );

    testGolden(
      'draws the radius of agents in world units',
      (game, tester) async {
        // Both agents have a radius of 6, the second one in a scaled parent.
        final region = NavigationRegion(
          bounds: const Rect.fromLTWH(0, 0, 80, 40),
          debug: NavigationDebug(flags: {NavigationDebugFlag.radius}),
        );
        game.addAll([
          region,
          PositionComponent(
            position: Vector2(20, 20),
            children: [
              NavigationAgent(
                agentType: const NavigationAgentType(radius: 6),
              )..debugMode = true,
            ],
          ),
          PositionComponent(
            position: Vector2(60, 20),
            scale: Vector2.all(2),
            children: [
              NavigationAgent(
                agentType: const NavigationAgentType(radius: 6),
              )..debugMode = true,
            ],
          ),
        ]);
        await game.ready();
        game.update(0);
      },
      size: Vector2(80, 40),
      goldenFile: '_goldens/navigation_debug_agent_radius.png',
    );
  });

  group('NavigationRegion debug', () {
    testWithFlameGame('is drawn over the world by default', (game) async {
      final region = NavigationRegion(bounds: const Rect.fromLTWH(0, 0, 9, 9));
      expect(region.priority, NavigationRegion.debugPriority);
      expect(
        NavigationRegion(bounds: Rect.zero, priority: 3).priority,
        3,
      );
      game.world.add(region);
      await game.ready();
      expect(region.bakedShapes, isEmpty);
    });

    testWithFlameGame('remembers the shapes it baked', (game) async {
      final shape = NavigationCircle(Vector2(5, 5), 2);
      final source = ShapesNavigationSource([shape]);
      final region = NavigationRegion(
        bounds: const Rect.fromLTWH(0, 0, 20, 20),
        sources: [source],
      );
      game.world.add(region);
      await game.ready();
      game.update(0);
      expect(region.bakedShapes, [shape]);

      source.shapes.clear();
      expect(region.bakedShapes, [shape]);
      region.bake();
      expect(region.bakedShapes, isEmpty);
    });
  });
}
