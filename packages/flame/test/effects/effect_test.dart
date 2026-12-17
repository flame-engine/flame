import 'package:flame/src/components/core/component.dart';
import 'package:flame/src/effects/controllers/effect_controller.dart';
import 'package:flame/src/effects/effect.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

class _MyEffect(super.controller) extends Effect {
  this {
    completed.whenComplete(() => ++completedCounter);
  }

  int completedCounter = 0;

  double x = -1;
  Function()? onStartCallback;

  @override
  void apply(double progress) {
    x = progress;
  }

  @override
  void reset() {
    super.reset();
    x = -1;
  }

  @override
  void onStart() {
    super.onStart();
    onStartCallback?.call();
  }
}

void main() {
  group('Effect', () {
    test('pause & resume', () {
      final effect = _MyEffect(EffectController(duration: 10));
      expect(effect.x, -1);
      expect(effect.isPaused, false);

      effect.update(0);
      expect(effect.x, 0);

      effect.update(1);
      expect(effect.x, closeTo(0.1, 1e-15));

      effect.update(2);
      expect(effect.x, closeTo(0.3, 1e-15));

      effect.pause();
      effect.update(5);
      effect.update(2);
      expect(effect.x, closeTo(0.3, 1e-15));

      effect.resume();
      effect.update(1);
      expect(effect.x, closeTo(0.4, 1e-15));

      effect.pause();
      effect.update(1000);
      expect(effect.isPaused, true);

      effect.reset();
      expect(effect.isPaused, false);
      expect(effect.x, -1);

      effect.update(5);
      expect(effect.x, closeTo(0.5, 1e-15));

      effect.update(5);
      expect(effect.x, closeTo(1, 1e-15));
    });

    test(
      'Completed future return on complete',
      () async {
        final effect = _MyEffect(EffectController(duration: 2));
        final completer = effect.completed;

        effect.update(4);
        await expectLater(completer, completes);
      },
    );

    testWithFlameGame(
      'removeOnFinish = true',
      (game) async {
        final component = Component();
        game.add(component);
        final effect = _MyEffect(EffectController(duration: 1));
        component.add(effect);
        await game.ready();
        expect(component.children.length, 1);

        expect(effect.removeOnFinish, true);
        expect(effect.isMounted, true);
        game.update(1);

        expect(effect.controller.completed, true);
        game.update(0);
        expect(effect.isMounted, false);
        expect(component.children.length, 0);
      },
    );

    testWithFlameGame(
      'removeOnFinish = false',
      (game) async {
        final component = Component();
        game.add(component);
        final effect = _MyEffect(EffectController(duration: 1));
        effect.removeOnFinish = false;
        component.add(effect);
        await game.ready();
        expect(component.children.length, 1);

        expect(effect.removeOnFinish, false);
        expect(effect.isMounted, true);

        // After the effect completes, it still remains mounted
        game.update(1);
        expect(effect.x, 1);
        expect(effect.controller.completed, true);
        game.update(0);
        expect(effect.isMounted, true);
        expect(component.children.length, 1);

        // Even as more time is passing, the effect remains mounted and in
        // the completed state
        game.update(10);
        expect(effect.x, 1);
        expect(effect.isMounted, true);
        expect(effect.controller.completed, true);

        // However, once the effect is reset, it goes to its initial state
        effect.reset();
        expect(effect.x, -1);
        expect(effect.controller.completed, false);

        game.update(0.5);
        expect(effect.x, 0.5);
        expect(effect.controller.completed, false);

        // Now the effect completes once again, but still remains mounted
        game.update(0.5);
        expect(effect.controller.completed, true);
        expect(effect.x, 1);
        game.update(0);
        expect(effect.isMounted, true);
      },
    );

    test('onStart & onFinish', () {
      var nStarted = 0;
      var nFinished = 0;
      final effect = _MyEffect(EffectController(duration: 1))
        ..onStartCallback = () {
          nStarted++;
        }
        ..onComplete = () {
          nFinished++;
        };

      effect.update(0);
      expect(effect.x, 0);
      expect(nStarted, 1);
      expect(nFinished, 0);

      effect.update(0.5);
      expect(effect.x, 0.5);
      expect(nStarted, 1);
      expect(nFinished, 0);

      effect.update(0.5);
      expect(effect.controller.completed, true);
      expect(effect.x, 1);
      expect(nStarted, 1);
      expect(nFinished, 1);

      // As more time passes, `onStart` and `onFinish` are no longer called
      effect.update(0.5);
      expect(effect.x, 1);
      expect(nStarted, 1);
      expect(nFinished, 1);

      // However, if we reset the effect, the callbacks will be invoked again
      effect.reset();
      effect.update(0);
      expect(nStarted, 2);
      expect(nFinished, 1);
      effect.update(1);
      expect(nStarted, 2);
      expect(nFinished, 2);
    });

    test('zero duration effect starts once its delay runs out', () {
      var nStarted = 0;
      final effect = _MyEffect(EffectController(duration: 0, startDelay: 0.5))
        ..onStartCallback = () {
          nStarted++;
        };

      for (var i = 0; i < 60; i++) {
        effect.update(1 / 60);
      }
      expect(nStarted, 1);
      expect(effect.x, 1);
    });

    test('delay and duration both elapsing within one update', () {
      var nStarted = 0;
      final effect = _MyEffect(EffectController(duration: 1, startDelay: 1))
        ..onStartCallback = () {
          nStarted++;
        };

      effect.update(3);
      expect(effect.controller.completed, true);
      expect(nStarted, 1);
      expect(effect.x, 1);
    });
  });
}
