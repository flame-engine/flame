import 'dart:math';

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/extensions.dart';
import 'package:flame_navigation/flame_navigation.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HitboxNavigationSource', () {
    testWithFlameGame('bakes the hitboxes in world coordinates', (game) async {
      final world = game.world;
      world.addAll([
        PositionComponent(
          position: Vector2(10, 20),
          scale: Vector2.all(2),
          children: [RectangleHitbox(size: Vector2(5, 5))],
        ),
        PositionComponent(
          position: Vector2(100, 100),
          angle: pi / 2,
          children: [
            PolygonHitbox([Vector2(0, 0), Vector2(10, 0), Vector2(0, 10)]),
          ],
        ),
        PositionComponent(
          children: [CircleHitbox(radius: 4, position: Vector2(50, 50))],
        ),
      ]);
      await game.ready();

      final shapes = HitboxNavigationSource(world).collect().toList();
      expect(shapes, hasLength(3));
      final rect = shapes[0] as NavigationPolygon;
      expect(rect.bounds, const Rect.fromLTRB(10, 20, 20, 30));
      final triangle = shapes[1] as NavigationPolygon;
      final bounds = triangle.bounds;
      expect(bounds.left, closeTo(90, 1e-6));
      expect(bounds.right, closeTo(100, 1e-6));
      expect(bounds.top, closeTo(100, 1e-6));
      expect(bounds.bottom, closeTo(110, 1e-6));
      final circle = shapes[2] as NavigationCircle;
      expect(circle.center, Vector2(54, 54));
      expect(circle.radius, 4);
      expect(shapes.every((shape) => shape.isObstacle), isTrue);
    });

    testWithFlameGame('covers circles that are stretched or flipped', (
      game,
    ) async {
      final world = game.world;
      world.addAll([
        PositionComponent(
          scale: Vector2(3, 1),
          children: [CircleHitbox(radius: 2)],
        ),
        PositionComponent(
          scale: Vector2(-2, 2),
          children: [CircleHitbox(radius: 2)],
        ),
      ]);
      await game.ready();

      final shapes = HitboxNavigationSource(world).collect().toList();
      final stretched = shapes[0] as NavigationCircle;
      final flipped = shapes[1] as NavigationCircle;
      // The circle around the longest axis of the ellipse.
      expect(stretched.radius, 6);
      expect(flipped.radius, 4);
    });

    testWithFlameGame('covers circles that are stretched, turned, then '
        'stretched again', (game) async {
      // Stretched 3 times vertically, turned to be horizontal, then stretched
      // 3 times horizontally: the ellipse is 9 times as long as the circle.
      final world = game.world;
      world.add(
        PositionComponent(
          scale: Vector2(3, 1),
          children: [
            PositionComponent(
              scale: Vector2(1, 3),
              angle: pi / 2,
              children: [CircleHitbox(radius: 1)],
            ),
          ],
        ),
      );
      await game.ready();

      final circle =
          HitboxNavigationSource(world).collect().single as NavigationCircle;
      expect(circle.radius, closeTo(9, 1e-6));
    });

    testWithFlameGame('leaves out screen hitboxes and filtered hitboxes', (
      game,
    ) async {
      final world = game.world;
      final kept = RectangleHitbox(size: Vector2.all(4));
      world.addAll([
        PositionComponent(children: [kept]),
        ScreenHitbox(),
        PositionComponent(
          children: [
            RectangleHitbox(size: Vector2.all(4))
              ..collisionType = CollisionType.inactive,
          ],
        ),
      ]);
      await game.ready();

      final source = HitboxNavigationSource(
        world,
        filter: (hitbox) => hitbox.collisionType != CollisionType.inactive,
        area: 3,
      );
      final shapes = source.collect().toList();
      expect(shapes, hasLength(1));
      expect(shapes.single.area, 3);
      expect(shapes.single.bounds, const Rect.fromLTWH(0, 0, 4, 4));
    });

    testWithFlameGame('only bakes the hitboxes under its root', (game) async {
      final inside = PositionComponent(
        children: [RectangleHitbox(size: Vector2.all(4))],
      );
      game.world.addAll([
        inside,
        PositionComponent(children: [RectangleHitbox(size: Vector2.all(4))]),
      ]);
      await game.ready();

      expect(HitboxNavigationSource(inside).collect(), hasLength(1));
      expect(HitboxNavigationSource(game.world).collect(), hasLength(2));
    });

    testWithFlameGame('leaves out the hitboxes that are being removed', (
      game,
    ) async {
      final hitbox = RectangleHitbox(size: Vector2.all(4));
      final parent = PositionComponent(
        children: [RectangleHitbox(size: Vector2.all(4))],
      );
      game.world.addAll([
        PositionComponent(children: [hitbox]),
        parent,
        PositionComponent(children: [RectangleHitbox(size: Vector2.all(4))]),
      ]);
      await game.ready();
      final source = HitboxNavigationSource(game.world);
      expect(source.collect(), hasLength(3));

      // Before the next update, they are still mounted, but being removed.
      hitbox.removeFromParent();
      parent.removeFromParent();
      expect(hitbox.isMounted, isTrue);
      expect(source.collect(), hasLength(1));

      await game.ready();
      expect(source.collect(), hasLength(1));
    });

    testWithFlameGame('does not see the hitboxes added in the same update', (
      game,
    ) async {
      final source = HitboxNavigationSource(game.world);
      game.world.add(
        PositionComponent(children: [RectangleHitbox(size: Vector2.all(4))]),
      );
      expect(source.collect(), isEmpty);

      await game.ready();
      expect(source.collect(), hasLength(1));
    });

    testWithFlameGame('leaves out the hitboxes of agents', (game) async {
      final agent = NavigationAgent();
      final body = PositionComponent(
        children: [
          RectangleHitbox(size: Vector2.all(4)),
          PositionComponent(children: [CircleHitbox(radius: 2)]),
          agent,
        ],
      );
      game.world.addAll([
        body,
        PositionComponent(children: [RectangleHitbox(size: Vector2.all(4))]),
      ]);
      await game.ready();
      final source = HitboxNavigationSource(game.world);
      expect(source.collect(), hasLength(1));

      // Without its agent, the body is in the way again.
      agent.removeFromParent();
      await game.ready();
      expect(source.collect(), hasLength(3));
    });

    testWithFlameGame('leaves out the hitboxes of obstacles', (game) async {
      game.world.addAll([
        NavigationObstacle.rectangle(
          size: Vector2.all(4),
          children: [
            RectangleHitbox(),
            PositionComponent(children: [CircleHitbox(radius: 2)]),
          ],
        ),
        PositionComponent(children: [RectangleHitbox(size: Vector2.all(4))]),
      ]);
      await game.ready();
      final source = HitboxNavigationSource(game.world);
      expect(source.collect(), hasLength(1));
    });
  });
}
