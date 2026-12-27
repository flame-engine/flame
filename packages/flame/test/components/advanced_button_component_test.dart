import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('AdvancedButtonComponent', () {
    testGolden(
      'label renders correctly',
      (game, tester) async {
        game.add(
          AdvancedButtonComponent(
            defaultSkin: RectangleComponent(size: Vector2(40, 20)),
            defaultLabel: RectangleComponent(
              size: Vector2(10, 5),
              paint: Paint()..color = const Color(0xFFFF0000),
            ),
          ),
        );
      },
      size: Vector2(50, 30),
      goldenFile: '_goldens/advanced_button_component.png',
    );

    testWithFlameGame('correctly registers taps', (game) async {
      var pressedTimes = 0;
      var releasedTimes = 0;
      final initialGameSize = Vector2.all(200);
      final componentSize = Vector2.all(10);
      final buttonPosition = Vector2.all(100);
      late final AdvancedButtonComponent button;
      game.onGameResize(initialGameSize);
      await game.ensureAdd(
        button = AdvancedButtonComponent(
          defaultSkin: RectangleComponent(size: componentSize),
          onPressed: () => pressedTimes++,
          onReleased: () => releasedTimes++,
          position: buttonPosition,
          size: componentSize,
        ),
      );

      expect(pressedTimes, 0);
      expect(releasedTimes, 0);
      final tapDispatcher = game.firstChild<MultiTapDispatcher>()!;

      tapDispatcher.handleTapDown(1, TapDownDetails());
      expect(pressedTimes, 0);
      expect(releasedTimes, 0);

      tapDispatcher.handleTapUp(
        1,
        createTapUpDetails(
          globalPosition: button.positionOfAnchor(Anchor.center).toOffset(),
        ),
      );
      expect(pressedTimes, 0);
      expect(releasedTimes, 0);

      tapDispatcher.handleTapDown(
        1,
        TapDownDetails(globalPosition: buttonPosition.toOffset()),
      );
      expect(pressedTimes, 1);
      expect(releasedTimes, 0);

      tapDispatcher.handleTapUp(
        1,
        createTapUpDetails(globalPosition: buttonPosition.toOffset()),
      );
      expect(pressedTimes, 1);
      expect(releasedTimes, 1);

      tapDispatcher.handleTapDown(
        1,
        TapDownDetails(globalPosition: buttonPosition.toOffset()),
      );
      tapDispatcher.handleTapCancel(1);
      expect(pressedTimes, 2);
      expect(releasedTimes, 1);
    });

    testWithFlameGame('returns to the default state on tap cancel', (
      game,
    ) async {
      var cancelledTimes = 0;
      final states = <ButtonState>[];
      final componentSize = Vector2.all(10);
      final buttonPosition = Vector2.all(100);
      game.onGameResize(Vector2.all(200));
      await game.ensureAdd(
        AdvancedButtonComponent(
          defaultSkin: RectangleComponent(size: componentSize),
          downSkin: RectangleComponent(size: componentSize),
          onCancelled: () => cancelledTimes++,
          onChangeState: states.add,
          position: buttonPosition,
          size: componentSize,
        ),
      );
      final tapDispatcher = game.firstChild<MultiTapDispatcher>()!;

      tapDispatcher.handleTapDown(
        1,
        TapDownDetails(globalPosition: buttonPosition.toOffset()),
      );
      expect(states, [ButtonState.down]);
      expect(cancelledTimes, 0);

      tapDispatcher.handleTapCancel(1);
      expect(states, [ButtonState.down, ButtonState.up]);
      expect(cancelledTimes, 1);
    });

    testWithFlameGame('correctly registers taps onGameResize', (game) async {
      var pressedTimes = 0;
      var releasedTimes = 0;
      final initialGameSize = Vector2.all(100);
      final componentSize = Vector2.all(10);
      final buttonPosition = Vector2.all(100);
      late final AdvancedButtonComponent button;
      game.onGameResize(initialGameSize);
      await game.ensureAdd(
        button = AdvancedButtonComponent(
          defaultSkin: RectangleComponent(size: componentSize),
          onPressed: () => pressedTimes++,
          onReleased: () => releasedTimes++,
          position: buttonPosition,
          size: componentSize,
        ),
      );
      final previousPosition = button
          .positionOfAnchor(Anchor.center)
          .toOffset();
      game.onGameResize(initialGameSize * 2);
      final tapDispatcher = game.firstChild<MultiTapDispatcher>()!;

      tapDispatcher.handleTapDown(
        1,
        TapDownDetails(globalPosition: previousPosition),
      );
      expect(pressedTimes, 1);
      expect(releasedTimes, 0);

      tapDispatcher.handleTapUp(
        1,
        createTapUpDetails(globalPosition: previousPosition),
      );
      expect(pressedTimes, 1);
      expect(releasedTimes, 1);

      tapDispatcher.handleTapDown(
        1,
        TapDownDetails(globalPosition: previousPosition),
      );
      tapDispatcher.handleTapCancel(1);
      expect(pressedTimes, 2);
      expect(releasedTimes, 1);
    });

    testWithFlameGame('correctly work isDisabled', (game) async {
      var pressedTimes = 0;
      var releasedTimes = 0;
      final initialGameSize = Vector2.all(100);
      final componentSize = Vector2.all(10);
      final buttonPosition = Vector2.all(100);
      late final AdvancedButtonComponent button;
      game.onGameResize(initialGameSize);
      await game.ensureAdd(
        button = AdvancedButtonComponent(
          defaultSkin: RectangleComponent(size: componentSize),
          onPressed: () => pressedTimes++,
          onReleased: () => releasedTimes++,
          position: buttonPosition,
          size: componentSize,
        ),
      );
      button.isDisabled = true;
      final previousPosition = button
          .positionOfAnchor(Anchor.center)
          .toOffset();
      game.onGameResize(initialGameSize * 2);
      final tapDispatcher = game.firstChild<MultiTapDispatcher>()!;

      tapDispatcher.handleTapDown(
        1,
        TapDownDetails(globalPosition: previousPosition),
      );
      expect(pressedTimes, 0);
      expect(releasedTimes, 0);

      tapDispatcher.handleTapUp(
        1,
        createTapUpDetails(globalPosition: previousPosition),
      );
      expect(pressedTimes, 0);
      expect(releasedTimes, 0);

      tapDispatcher.handleTapDown(
        1,
        TapDownDetails(globalPosition: previousPosition),
      );
      tapDispatcher.handleTapCancel(1);
      expect(pressedTimes, 0);
      expect(releasedTimes, 0);
    });

    for (final cancelTap in [false, true]) {
      final ending = cancelTap ? 'cancelled' : 'released';
      testWithFlameGame(
        'is not down when enabled after a tap was $ending while disabled',
        (game) async {
          var releasedTimes = 0;
          var cancelledTimes = 0;
          final states = <ButtonState>[];
          final componentSize = Vector2.all(10);
          final buttonPosition = Vector2.all(100);
          late final AdvancedButtonComponent button;
          game.onGameResize(Vector2.all(200));
          await game.ensureAdd(
            button = AdvancedButtonComponent(
              defaultSkin: RectangleComponent(size: componentSize),
              downSkin: RectangleComponent(size: componentSize),
              onPressed: () => button.isDisabled = true,
              onReleased: () => releasedTimes++,
              onCancelled: () => cancelledTimes++,
              onChangeState: states.add,
              position: buttonPosition,
              size: componentSize,
            ),
          );
          final tapDispatcher = game.firstChild<MultiTapDispatcher>()!;

          tapDispatcher.handleTapDown(
            1,
            TapDownDetails(globalPosition: buttonPosition.toOffset()),
          );
          if (cancelTap) {
            tapDispatcher.handleTapCancel(1);
          } else {
            tapDispatcher.handleTapUp(
              1,
              createTapUpDetails(globalPosition: buttonPosition.toOffset()),
            );
          }
          expect(states, [ButtonState.disabled]);

          button.isDisabled = false;
          expect(states, [ButtonState.disabled, ButtonState.up]);
          expect(releasedTimes, 0);
          expect(cancelledTimes, 0);
        },
      );
    }

    testWidgets(
      '[#1723] can be pressed while the engine is paused',
      (tester) async {
        final game = FlameGame();
        game.add(
          AdvancedButtonComponent(
            defaultSkin: CircleComponent(radius: 40),
            downSkin: CircleComponent(radius: 40),
            position: Vector2(400, 300),
            anchor: Anchor.center,
            onPressed: () {
              game.pauseEngine();
              game.overlays.add('pause-menu');
            },
          ),
        );
        await tester.pumpWidget(
          GameWidget(
            game: game,
            overlayBuilderMap: {
              'pause-menu': (context, _) {
                return _SimpleStatelessWidget(
                  build: (context) {
                    return Center(
                      child: OutlinedButton(
                        onPressed: () {
                          game.overlays.remove('pause-menu');
                          game.resumeEngine();
                        },
                        child: const Text('Resume'),
                      ),
                    );
                  },
                );
              },
            },
          ),
        );
        await tester.pump();
        await tester.pump();

        await tester.tapAt(const Offset(400, 300));
        await tester.pump(const Duration(seconds: 1));
        expect(game.isPaused, true);

        await tester.tapAt(const Offset(400, 300));
        await tester.pump(const Duration(seconds: 1));
        expect(game.isPaused, false);
      },
    );
  });
}

class const _SimpleStatelessWidget({
  required final Widget Function(BuildContext) _build,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => _build(context);
}
