import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MoveToEffect', () {
    testWithFlameGame('simple linear movement', (game) async {
      final component = PositionComponent()..position = Vector2(3, 4);
      game.add(component);
      game.update(0);

      component.add(
        MoveToEffect(Vector2(5, -1), EffectController(duration: 1)),
      );
      game.update(0.5);
      expect(component.position.x, closeTo(3 * 0.5 + 5 * 0.5, 1e-15));
      expect(component.position.y, closeTo(4 * 0.5 + -1 * 0.5, 1e-15));
      game.update(0.5);
      expect(component.position.x, closeTo(5, 1e-15));
      expect(component.position.y, closeTo(-1, 1e-15));
    });

    testWithFlameGame('curved speed to the current position', (game) async {
      final component = PositionComponent()..position = Vector2(3, 4);
      game.add(component);
      game.update(0);

      final effect = MoveToEffect(
        Vector2(3, 4),
        EffectController(speed: 10, curve: Curves.easeIn),
      );
      component.add(effect);
      game.update(0);
      game.update(0.1);
      expect(effect.controller.completed, true);
      expect(component.position, Vector2(3, 4));
      expect(effect.isMounted, false);
    });
  });
}
