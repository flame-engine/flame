import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('InfiniteEffectController', () {
    test('basic properties', () {
      final ec = InfiniteEffectController(LinearEffectController(1));
      expect(ec.isInfinite, true);
      expect(ec.isRandom, false);
      expect(ec.duration, double.infinity);
      expect(ec.started, true);
      expect(ec.completed, false);
      expect(ec.progress, 0);
    });

    test('reset', () {
      final ec = InfiniteEffectController(LinearEffectController(1));
      ec.setToEnd();
      expect(ec.started, true);
      expect(ec.completed, false);
      expect(ec.progress, 1);
      ec.setToStart();
      expect(ec.started, true);
      expect(ec.completed, false);
      expect(ec.progress, 0);
    });

    testRandom('advance', (Random random) {
      final ec = InfiniteEffectController(LinearEffectController(1));
      var totalTime = 0.0;
      while (totalTime < 10) {
        final dt = random.nextDouble() * 0.1;
        totalTime += dt;
        expect(ec.advance(dt), 0);
        expect(ec.progress, closeTo(totalTime % 1, 5e-14));
      }
      expect(ec.completed, false);
    });

    testRandom('recede', (Random random) {
      final ec = InfiniteEffectController(LinearEffectController(1));
      var totalTime = 0.0;
      while (totalTime < 10) {
        final dt = random.nextDouble() * 0.1;
        totalTime += dt;
        expect(ec.recede(dt), 0);
        expect(ec.progress, closeTo((11 - totalTime) % 1, 5e-14));
      }
      expect(ec.completed, false);
    });

    group('zero-duration child', () {
      test('advance returns instead of looping forever', () {
        final ec = InfiniteEffectController(LinearEffectController(0));
        expect(ec.advance(0.5), 0);
        expect(ec.progress, 1);
        expect(ec.completed, false);
        expect(ec.advance(0.25), 0);
        expect(ec.progress, 1);
        expect(ec.completed, false);
      });

      test('recede returns instead of looping forever', () {
        final ec = InfiniteEffectController(LinearEffectController(0));
        expect(ec.recede(0.5), 0);
        expect(ec.progress, 1);
        expect(ec.completed, false);
        expect(ec.recede(0.25), 0);
        expect(ec.progress, 1);
        expect(ec.completed, false);
      });

      testWithFlameGame(
        'MoveToEffect with a speed on a target at its destination',
        (game) async {
          final component = PositionComponent()..position = Vector2(10, 10);
          game.add(component);
          game.update(0);

          final effect = MoveToEffect(
            Vector2(10, 10),
            EffectController(speed: 50, infinite: true, alternate: true),
          );
          component.add(effect);
          game.update(0.016);
          game.update(0.016);

          expect(component.position, Vector2(10, 10));
          expect(effect.controller.completed, false);
          expect(effect.isMounted, true);
        },
      );
    });
  });
}
