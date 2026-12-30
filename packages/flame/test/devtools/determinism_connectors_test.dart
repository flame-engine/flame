import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/devtools.dart';
import 'package:flame/effects.dart';
import 'package:flame/experimental.dart';
import 'package:flame/extensions.dart';
import 'package:flame/game.dart';
import 'package:flame/math.dart';
import 'package:flame/particles.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _TimedGame() extends FlameGame with HasTimeScale {
  double worldTime = 0;

  @override
  void onLoad() {
    world.add(_Clock(this));
  }
}

class _Clock(final _TimedGame game) extends Component {
  @override
  void update(double dt) => game.worldTime += dt;
}

/// A game like the one in the documentation of `flame seed`, that also has a
/// component which uses the fallback.
class _LevelGame() extends FlameGame with HasRandomSeed {
  Random random = Random();

  @override
  Future<void> onLoad() => startLevel();

  @override
  Future<void> onRandomSeed(int seed) {
    random = Random(seed);
    return startLevel();
  }

  Future<void> startLevel() {
    world = _LevelWorld(random);
    return world.loaded;
  }
}

class _LevelWorld(final Random random) extends World {
  @override
  void onLoad() {
    add(PositionComponent(position: Vector2.random(random)));
    add(
      SpawnComponent.periodRange(
        factory: (_) => PositionComponent(),
        minPeriod: 0.1,
        maxPeriod: 0.5,
        area: Rectangle.fromLTWH(0, 0, 100, 100),
      ),
    );
  }
}

class _SeededGame() extends FlameGame with HasRandomSeed {
  Random random = Random();
  final Random heldFallback = randomFallback;
  final numbers = <int>[];
  int? fallbackNumber;
  Completer<void>? completer;

  @override
  Future<void> onRandomSeed(int seed) async {
    random = Random(seed);
    fallbackNumber = heldFallback.nextInt(1 << 30);
    await completer?.future;
    numbers.add(random.nextInt(1 << 30));
  }
}

/// Calls the service extension [name] for [game], like a request does.
Future<ServiceExtensionResponse> _call(
  FlameGame game,
  String name, [
  Map<String, String> parameters = const {},
]) {
  final extension = 'ext.flame_devtools.$name';
  final handler = DevToolsService.instance.connectors
      .map((connector) => connector.gameExtensions[extension])
      .nonNulls
      .single;
  return handler(game, parameters);
}

Object? _result(ServiceExtensionResponse response) {
  expect(response.errorDetail, isNull);
  return json.decode(response.result!);
}

void main() {
  group('time scale', () {
    Future<_TimedGame> show(WidgetTester tester) async {
      final game = _TimedGame();
      await tester.pumpWidget(GameWidget(game: game));
      await tester.pump();
      await tester.pump();
      game.worldTime = 0;
      return game;
    }

    testWidgets('scales the time of the running game', (tester) async {
      final game = await show(tester);
      expect(_result(await _call(game, 'getTimeScale')), {'time_scale': 1});

      expect(
        _result(await _call(game, 'setTimeScale', {'time_scale': '0.5'})),
        {'time_scale': 0.5},
      );
      await tester.pump(const Duration(seconds: 1));

      expect(game.worldTime, closeTo(0.5, 1e-9));
      expect(_result(await _call(game, 'getTimeScale')), {'time_scale': 0.5});
    });

    testWidgets('is multiplied with the one of the game', (tester) async {
      final game = await show(tester);
      await _call(game, 'setTimeScale', {'time_scale': '0.5'});
      game.timeScale = 4;
      await tester.pump(const Duration(seconds: 1));

      expect(game.worldTime, closeTo(2, 1e-9));
      expect(game.timeScale, 4);
    });

    testWidgets('does not apply to a step, but the one of the game does', (
      tester,
    ) async {
      final game = await show(tester);
      await _call(game, 'setTimeScale', {'time_scale': '0.5'});
      game.pauseEngine();
      await _call(game, 'step', {'step_time': '1'});
      expect(game.worldTime, closeTo(1, 1e-9));

      game.timeScale = 3;
      await _call(game, 'step', {'step_time': '1'});
      expect(game.worldTime, closeTo(4, 1e-9));
    });

    testWidgets('is kept while paused and when attached again', (tester) async {
      final game = await show(tester);
      game.pauseEngine();
      await _call(game, 'setTimeScale', {'time_scale': '2'});
      game.resumeEngine();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(game.worldTime, closeTo(2, 1e-9));

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(GameWidget(game: game));
      await tester.pump();
      await tester.pump();
      game.worldTime = 0;
      await tester.pump(const Duration(seconds: 1));
      expect(game.worldTime, closeTo(2, 1e-9));
    });

    testWithFlameGame('rejects invalid time scales', (game) async {
      for (final value in ['0', '-1', 'Infinity', 'NaN', 'fast']) {
        final response = await _call(game, 'setTimeScale', {
          'time_scale': value,
        });
        expect(response.errorDetail, contains('has to be a positive number'));
      }
      expect(game.gameLoopTimeScale, 1);
    });
  });

  group('random seed', () {
    testWithGame<_SeededGame>(
      'seeds the game and the fallback before it',
      _SeededGame.new,
      (game) async {
        expect(
          _result(await _call(game, 'setRandomSeed', {'seed': '42'})),
          {'seed': 42},
        );

        expect(game.numbers, [Random(42).nextInt(1 << 30)]);
        expect(game.fallbackNumber, Random(42).nextInt(1 << 30));
      },
    );

    testWithGame<_SeededGame>('waits for the game', _SeededGame.new, (
      game,
    ) async {
      final completer = game.completer = Completer();
      var isDone = false;
      final response = _call(game, 'setRandomSeed', {'seed': '1'})
        ..whenComplete(() => isDone = true).ignore();
      await Future<void>.delayed(Duration.zero);
      expect(isDone, isFalse);

      completer.complete();
      await response;
      expect(game.numbers, hasLength(1));
    });

    testWithGame<_SeededGame>(
      'makes everything in Flame without its own Random repeatable',
      _SeededGame.new,
      (game) async {
        Future<List<Object?>> sample() async {
          await _call(game, 'setRandomSeed', {'seed': '7'});
          final emitter = ParticleEmitterComponent(
            emitter: ParticleEmitter(maxParticles: 1),
            renderer: CallbackParticleRenderer((_, _) {}),
          );
          return [
            ColorExtension.random(),
            RandomEffectController.uniform(
              LinearEffectController(1),
              min: 0,
              max: 100,
            ).duration,
            [for (var i = 0; i < 100; i++) i].random(),
            emitter.random.nextDouble(),
          ];
        }

        expect(await sample(), await sample());
      },
    );

    testWidgets('makes a paused game that is stepped repeatable', (
      tester,
    ) async {
      final game = _LevelGame();
      await tester.pumpWidget(GameWidget(game: game));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1234));
      game.pauseEngine();

      Future<List<Vector2>> play(int seed) async {
        await _call(game, 'setRandomSeed', {'seed': '$seed'});
        for (var i = 0; i < 120; i++) {
          await _call(game, 'step', {'step_time': '0.016667'});
        }
        return [
          for (final component
              in game.world.children.whereType<PositionComponent>())
            component.position.clone(),
        ];
      }

      final first = await play(42);
      expect(first.length, greaterThan(4));
      expect(await play(42), first);
      // Seeding it again without a step in between starts over just the same.
      await _call(game, 'setRandomSeed', {'seed': '42'});
      expect(await play(42), first);
      expect(await play(43), isNot(first));
    });

    testWithFlameGame('is rejected by a game that did not opt in', (
      game,
    ) async {
      final response = await _call(game, 'setRandomSeed', {'seed': '42'});
      expect(response.errorDetail, contains('add the HasRandomSeed mixin'));
    });

    testWithGame<_SeededGame>('has to be an integer', _SeededGame.new, (
      game,
    ) async {
      for (final parameters in [
        <String, String>{},
        {'seed': '1.5'},
      ]) {
        final response = await _call(game, 'setRandomSeed', parameters);
        expect(response.errorDetail, contains('has to be an integer'));
      }
      expect(game.numbers, isEmpty);
    });
  });
}
