import 'package:flame/sprite.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

void main() {
  group('SpriteAnimationTicker', () {
    test('onStart called for single-frame animation', () {
      var counter = 0;
      final sprite = _MockSprite();
      final animationTicker = SpriteAnimation.spriteList(
        [sprite],
        stepTime: 1,
        loop: false,
      ).createTicker()..onStart = () => counter++;

      expect(counter, 0);
      animationTicker.update(0.5);
      expect(counter, 1);
      animationTicker.update(1);
      expect(counter, 1);
    });

    test('onComplete called for single-frame animation', () {
      var counter = 0;
      final sprite = _MockSprite();
      final animationTicker = SpriteAnimation.spriteList(
        [sprite],
        stepTime: 1,
        loop: false,
      ).createTicker()..onComplete = () => counter++;
      expect(counter, 0);
      animationTicker.update(0.5);
      expect(counter, 0);
      animationTicker.update(0.5);
      expect(counter, 1);
      animationTicker.update(1);
      expect(counter, 1);
    });

    test(
      'verify call is being made at first of frame for multi-frame animation',
      () {
        var timePassed = 0.0;
        const dt = 0.03;
        var timesCalled = 0;
        final sprite = _MockSprite();
        final spriteList = [sprite, sprite, sprite];
        final animationTicker = SpriteAnimation.spriteList(
          spriteList,
          stepTime: 1,
          loop: false,
        ).createTicker();
        animationTicker.onFrame = (index) {
          expect(timePassed, closeTo(index * 1.0, dt));
          timesCalled++;
        };
        while (timePassed <= spriteList.length) {
          timePassed += dt;
          animationTicker.update(dt);
        }
        expect(timesCalled, spriteList.length);
      },
    );

    test('test sequence of event lifecycle for an animation', () {
      var animationStarted = false;
      var animationRunning = false;
      var animationComplete = false;
      final sprite = _MockSprite();
      final animationTicker = SpriteAnimation.spriteList(
        [sprite],
        stepTime: 1,
        loop: false,
      ).createTicker();
      animationTicker.onStart = () {
        expect(animationStarted, false);
        expect(animationRunning, false);
        expect(animationComplete, false);
        animationStarted = true;
        animationRunning = true;
      };
      animationTicker.onFrame = (index) {
        expect(animationStarted, true);
        expect(animationRunning, true);
        expect(animationComplete, false);
      };
      animationTicker.onComplete = () {
        expect(animationStarted, true);
        expect(animationRunning, true);
        expect(animationComplete, false);
        animationComplete = true;
      };
      animationTicker.update(1);
      expect(animationComplete, true);
    });

    test('completed completes', () {
      final sprite = _MockSprite();
      final animationTicker = SpriteAnimation.spriteList(
        [sprite],
        stepTime: 1,
        loop: false,
      ).createTicker();

      expectLater(animationTicker.completed, completes);

      animationTicker.update(1);
    });

    test('completed completes when the animation has already completed', () {
      final sprite = _MockSprite();
      final animationTicker = SpriteAnimation.spriteList(
        [sprite],
        stepTime: 1,
        loop: false,
      ).createTicker();

      animationTicker.update(1);
      expectLater(animationTicker.completed, completes);
    });

    test(
      "completed doesn't complete when the animation is yet to complete",
      () {
        final sprite = _MockSprite();
        final animationTicker = SpriteAnimation.spriteList(
          [sprite],
          stepTime: 1,
          loop: false,
        ).createTicker();

        expectLater(animationTicker.completed, doesNotComplete);
      },
    );

    test("completed doesn't complete when animation is looping", () {
      final sprite = _MockSprite();
      final animationTicker = SpriteAnimation.spriteList([
        sprite,
      ], stepTime: 1).createTicker();

      expectLater(animationTicker.completed, doesNotComplete);
    });

    test(
      "completed doesn't complete when animation is looping and on last frame",
      () {
        final sprite = _MockSprite();
        final animationTicker = SpriteAnimation.spriteList([
          sprite,
        ], stepTime: 1).createTicker();

        animationTicker.update(1);
        expectLater(animationTicker.completed, doesNotComplete);
      },
    );

    test("completed doesn't complete after the animation is reset", () {
      final sprite = _MockSprite();
      final animationTicker = SpriteAnimation.spriteList(
        [sprite],
        stepTime: 1,
        loop: false,
      ).createTicker();

      animationTicker.completed;
      animationTicker.update(1);
      expect(animationTicker.completeCompleter!.isCompleted, true);

      animationTicker.reset();
      animationTicker.completed;
      expect(animationTicker.completeCompleter!.isCompleted, false);
    });

    test('completed waits for the replay after onComplete resets it', () async {
      final ticker = SpriteAnimation.spriteList(
        [_MockSprite()],
        stepTime: 1,
        loop: false,
      ).createTicker();
      ticker.onComplete = ticker.reset;

      final firstRun = ticker.completed;
      ticker.update(1);
      await firstRun;

      var replayCompleted = false;
      final replay = ticker.completed.then((_) => replayCompleted = true);
      await Future<void>.value();
      expect(replayCompleted, isFalse);

      ticker.update(1);
      await replay;
      expect(replayCompleted, isTrue);
    });

    test('paused pauses ticket', () {
      final sprite = _MockSprite();
      final animationTicker = SpriteAnimation.spriteList(
        [sprite, sprite],
        stepTime: 1,
        loop: false,
      ).createTicker();

      expect(animationTicker.isPaused, false);
      expect(animationTicker.currentIndex, 0);
      animationTicker.update(1);
      expect(animationTicker.currentIndex, 1);
      animationTicker.paused = true;
      expect(animationTicker.isPaused, true);
      animationTicker.update(1);
      expect(animationTicker.currentIndex, 1);
      animationTicker.reset();
      expect(animationTicker.currentIndex, 0);
      expect(animationTicker.isPaused, false);
    });

    test('setToLast stays on the last frame of a looping animation', () {
      final sprite = _MockSprite();
      var completed = 0;
      final animationTicker = SpriteAnimation.spriteList(
        [sprite, sprite, sprite],
        stepTime: 1,
      ).createTicker()..onComplete = () => completed++;

      animationTicker.setToLast();
      expect(animationTicker.currentIndex, 2);
      expect(animationTicker.elapsed, 2);

      animationTicker.update(0.5);
      expect(animationTicker.currentIndex, 2);
      animationTicker.update(0.5);
      expect(animationTicker.currentIndex, 0);
      expect(animationTicker.done(), false);
      expect(completed, 0);
    });

    test('setToLast completes a paused animation that does not loop', () {
      final sprite = _MockSprite();
      var completed = 0;
      final animationTicker = SpriteAnimation.spriteList(
        [sprite, sprite],
        stepTime: 1,
        loop: false,
      ).createTicker()..paused = true;
      animationTicker.onComplete = () => completed++;
      final future = animationTicker.completed;

      animationTicker.setToLast();
      expect(animationTicker.currentIndex, 1);
      expect(animationTicker.done(), true);
      expect(completed, 1);
      expect(future, completes);
    });

    test('setToLast starts an animation that does not loop before it '
        'completes', () {
      final sprite = _MockSprite();
      final events = <String>[];
      final animationTicker =
          SpriteAnimation.spriteList(
              [sprite, sprite],
              stepTime: 1,
              loop: false,
            ).createTicker()
            ..onStart = (() => events.add('start'))
            ..onFrame = ((index) => events.add('frame $index'))
            ..onComplete = (() => events.add('complete'));

      animationTicker.setToLast();
      expect(events, ['start', 'frame 1', 'complete']);

      animationTicker.update(1);
      expect(events, ['start', 'frame 1', 'complete']);
    });

    test('setToLast starts a paused animation that does not loop before it '
        'completes', () {
      final sprite = _MockSprite();
      final events = <String>[];
      final animationTicker =
          SpriteAnimation.spriteList(
              [sprite, sprite],
              stepTime: 1,
              loop: false,
            ).createTicker()
            ..paused = true
            ..onStart = (() => events.add('start'))
            ..onFrame = ((index) => events.add('frame $index'))
            ..onComplete = (() => events.add('complete'));

      animationTicker.setToLast();
      expect(events, ['start', 'frame 1', 'complete']);
    });

    test('setToLast does not restart an animation that has already '
        'started', () {
      final sprite = _MockSprite();
      final events = <String>[];
      final animationTicker =
          SpriteAnimation.spriteList(
              [sprite, sprite, sprite],
              stepTime: 1,
              loop: false,
            ).createTicker()
            ..onStart = (() => events.add('start'))
            ..onFrame = ((index) => events.add('frame $index'))
            ..onComplete = (() => events.add('complete'));

      animationTicker.update(0.5);
      expect(events, ['start', 'frame 0']);

      animationTicker.setToLast();
      expect(events, ['start', 'frame 0', 'complete']);
    });

    test('setToLast starts a looping animation on its next update', () {
      final sprite = _MockSprite();
      final events = <String>[];
      final animationTicker =
          SpriteAnimation.spriteList(
              [sprite, sprite, sprite],
              stepTime: 1,
            ).createTicker()
            ..onStart = (() => events.add('start'))
            ..onFrame = ((index) => events.add('frame $index'))
            ..onComplete = (() => events.add('complete'));

      animationTicker.setToLast();
      expect(events, isEmpty);

      animationTicker.update(0.5);
      expect(events, ['start', 'frame 2']);

      animationTicker.update(0.5);
      expect(events, ['start', 'frame 2', 'frame 0']);
    });

    test('setToLast completes an animation only once', () {
      final sprite = _MockSprite();
      var completed = 0;
      final animationTicker = SpriteAnimation.spriteList(
        [sprite, sprite],
        stepTime: 1,
        loop: false,
      ).createTicker()..onComplete = () => completed++;
      animationTicker.completed;

      animationTicker.setToLast();
      animationTicker.setToLast();
      expect(completed, 1);
    });
  });
}

class _MockSprite() extends Mock implements Sprite;
