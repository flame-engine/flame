import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

import 'collision_test_helpers.dart';

void main() {
  group('QuadTree', () {
    testWithGame<HasQuadTreeCollidablesGame>(
      'keeps track of hitboxes that optimize moved to another node',
      () {
        final game = HasQuadTreeCollidablesGame();
        game.initializeCollisionDetection(
          mapDimensions: const Rect.fromLTWH(0, 0, 1000, 1000),
          maxObjects: 1,
        );
        return game;
      },
      (game) async {
        final tree = game.collisionDetection.broadphase.tree;
        final a = TestBlock(Vector2.all(10), Vector2.all(10));
        final b = TestBlock(Vector2.all(600), Vector2.all(10));
        await game.ensureAddAll([a, b]);
        game.update(0);

        b.removeFromParent();
        game.update(0);
        // Merges the quadrants, which moves the hitbox of a to the root node.
        tree.optimize();

        a.position = Vector2.all(20);
        game.update(0);
        expect(tree.hitboxes, [a.hitbox]);

        a.removeFromParent();
        game.update(0);
        expect(tree.hitboxes, isEmpty);
      },
    );

    testWithGame<HasQuadTreeCollidablesGame>(
      'hasMoved tells whether a hitbox moved since it was added',
      () {
        final game = HasQuadTreeCollidablesGame();
        game.initializeCollisionDetection(
          mapDimensions: const Rect.fromLTWH(0, 0, 1000, 1000),
        );
        return game;
      },
      (game) async {
        final tree = game.collisionDetection.broadphase.tree;
        final block = TestBlock(Vector2.all(10), Vector2.all(10));
        await game.ensureAdd(block);
        game.update(0);
        expect(tree.hasMoved(block.hitbox), isFalse);

        block.position = Vector2.all(20);
        expect(tree.hasMoved(block.hitbox), isTrue);

        block.position = Vector2.all(10);
        block.size = Vector2.all(20);
        expect(tree.hasMoved(block.hitbox), isTrue);
      },
    );
  });
}
