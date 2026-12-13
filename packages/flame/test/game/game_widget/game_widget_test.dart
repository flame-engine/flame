import 'dart:async';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class const _Wrapper({
  required final Widget child,
  final bool open = false,
}) extends StatefulWidget {
  @override
  State<_Wrapper> createState() => _WrapperState();
}

class _GameWithKeyboardEvents() extends FlameGame with KeyboardEvents {
  final List<LogicalKeyboardKey> keyEvents = [];

  @override
  KeyEventResult onKeyEvent(
    KeyEvent event,
    Set<LogicalKeyboardKey> keysPressed,
  ) {
    keyEvents.add(event.logicalKey);
    return KeyEventResult.handled;
  }
}

class _WrapperState() extends State<_Wrapper> {
  late bool _open;

  @override
  void initState() {
    super.initState();

    _open = widget.open;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            if (_open) Expanded(child: widget.child),
            ElevatedButton(
              child: const Text('Toggle'),
              onPressed: () {
                setState(() => _open = !_open);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _MyGame() extends FlameGame {
  bool onAttachCalled = false;
  bool onDetachCalled = false;

  @override
  void onAttach() {
    super.onAttach();

    onAttachCalled = true;
  }

  @override
  void onDetach() {
    super.onDetach();

    onDetachCalled = true;
  }
}

class _TappableComponent() extends PositionComponent with TapCallbacks;

FlameTester<_MyGame> _myGame({required bool open}) {
  return FlameTester(
    _MyGame.new,
    pumpWidget: (gameWidget, tester) async {
      await tester.pumpWidget(_Wrapper(open: open, child: gameWidget));
    },
  );
}

void main() {
  _myGame(open: false).testGameWidget(
    'calls onAttach when it enters the tree and onDetach and it leaves',
    verify: (game, tester) async {
      expect(game.onAttachCalled, isFalse);

      await tester.tap(find.text('Toggle'));
      // First will be the build of the wrapper
      await tester.pump();
      // Second will be the build of the game widget itself
      await tester.pump();

      expect(game.onAttachCalled, isTrue);
      expect(game.onDetachCalled, isFalse);

      await tester.tap(find.text('Toggle'));
      await tester.pump();

      expect(game.onDetachCalled, isTrue);
    },
  );

  testWidgets(
    'calls onAttach on the first attach when a component registers a gesture '
    'recognizer before it',
    (tester) async {
      // The tap dispatcher registers its recognizer when it mounts, which
      // refreshes the widget before the game has been attached.
      final game = _MyGame()..add(_TappableComponent());

      await tester.pumpWidget(
        _Wrapper(open: true, child: GameWidget(game: game)),
      );
      await tester.pump();
      await tester.pump();

      expect(game.isAttached, isTrue);
      expect(game.onAttachCalled, isTrue);
      expect(game.onDetachCalled, isFalse);

      await tester.tap(find.text('Toggle'));
      await tester.pump();

      expect(game.onDetachCalled, isTrue);
    },
  );

  _myGame(open: true).testGameWidget(
    'size is kept on game after a detach',
    verify: (game, tester) async {
      expect(game.hasLayout, isTrue);

      await tester.tap(find.text('Toggle'));
      await tester.pump();

      expect(game.isAttached, isFalse);
      expect(game.size, isNotNull);
      expect(game.hasLayout, isTrue);
    },
  );

  group('Subscription is valid after game change', () {
    testWidgets('Unmanaged to unmanaged', (tester) async {
      const key = Key('flame-game');
      final game1 = FlameGame();
      await tester.pumpWidget(GameWidget(key: key, game: game1));
      expect(game1.isMounted, true);
      expect(game1.gameStateListeners.length, 1);

      final game2 = FlameGame();
      await tester.pumpWidget(GameWidget(key: key, game: game2));
      final widget = tester.firstWidget<GameWidget>(
        find.byWidgetPredicate((widget) => widget is GameWidget),
      );
      expect(widget.game, game2);
      expect(game2.isMounted, true);
      expect(game2.gameStateListeners.length, 1);
      expect(game1.gameStateListeners.length, 0);
    });

    testWidgets('Unmanaged to managed', (tester) async {
      const key = Key('flame-game');
      final game1 = FlameGame();
      await tester.pumpWidget(GameWidget(key: key, game: game1));
      expect(game1.isMounted, true);
      expect(game1.gameStateListeners.length, 1);

      late final FlameGame game2;
      await tester.pumpWidget(
        GameWidget.managed(
          key: key,
          gameFactory: () => game2 = FlameGame(),
        ),
      );
      await tester.pump();
      final widget = tester.firstWidget<GameWidget>(
        find.byWidgetPredicate((widget) => widget is GameWidget),
      );

      expect(widget.game, null);

      expect(game1.gameStateListeners.length, 0);
      expect(game1.isAttached, false);

      expect(game2.gameStateListeners.length, 1);
      expect(game2.isAttached, true);
      expect(game2.isMounted, true);
    });

    testWidgets('Managed to unmanaged', (tester) async {
      const key = Key('flame-game');

      late final FlameGame game1;
      await tester.pumpWidget(
        GameWidget.managed(
          key: key,
          gameFactory: () => game1 = FlameGame(),
        ),
      );

      expect(game1.isMounted, true);
      expect(game1.gameStateListeners.length, 1);

      final game2 = FlameGame();
      await tester.pumpWidget(GameWidget(key: key, game: game2));
      await tester.pump();
      final widget = tester.firstWidget<GameWidget>(
        find.byWidgetPredicate((widget) => widget is GameWidget),
      );

      expect(widget.game, game2);

      expect(game1.gameStateListeners.length, 0);
      expect(game1.isAttached, false);

      expect(game2.gameStateListeners.length, 1);
      expect(game2.isAttached, true);
      expect(game2.isMounted, true);
    });

    testWidgets('Managed to managed', (tester) async {
      const key = Key('flame-game');

      late FlameGame game1;
      await tester.pumpWidget(
        GameWidget.managed(
          key: key,
          gameFactory: () => game1 = FlameGame(),
        ),
      );

      expect(game1.isMounted, true);
      expect(game1.gameStateListeners.length, 1);

      FlameGame? game2;
      await tester.pumpWidget(
        GameWidget.managed(
          key: key,
          gameFactory: () => game2 = FlameGame(),
        ),
      );
      await tester.pump();
      final widget = tester.firstWidget<GameWidget>(
        find.byWidgetPredicate((widget) => widget is GameWidget),
      );

      expect(widget.game, null);

      expect(game1.gameStateListeners.length, 1);
      expect(game1.isAttached, true);

      expect(game2, isNull);
    });
  });

  group('focus', () {
    testWidgets('autofocus starts focused', (tester) async {
      final gameFocusNode = FocusNode();

      await tester.pumpWidget(
        GameWidget(
          focusNode: gameFocusNode,
          game: FlameGame(),
          // ignore: avoid_redundant_argument_values
          autofocus: true,
        ),
      );

      expect(gameFocusNode.hasFocus, isTrue);
    });

    testWidgets('autofocus false does not start focused', (tester) async {
      final gameFocusNode = FocusNode();

      await tester.pumpWidget(
        GameWidget(
          focusNode: gameFocusNode,
          game: FlameGame(),
          autofocus: false,
        ),
      );

      expect(gameFocusNode.hasFocus, isFalse);
    });

    group('overlay with focus', () {
      testWidgets('autofocus on overlay', (tester) async {
        final gameFocusNode = FocusNode();
        final overlayFocusNode = FocusNode();

        final game = FlameGame();

        await tester.pumpWidget(
          GameWidget(
            focusNode: gameFocusNode,
            game: game,
            autofocus: false,
            initialActiveOverlays: const ['some-overlay'],
            overlayBuilderMap: {
              'some-overlay': (buildContext, game) {
                return Focus(
                  focusNode: overlayFocusNode,
                  autofocus: true,
                  child: const SizedBox.shrink(),
                );
              },
            },
          ),
        );

        await game.toBeLoaded();
        await tester.pump();

        expect(gameFocusNode.hasPrimaryFocus, isFalse);
        expect(gameFocusNode.hasFocus, isTrue);
        expect(overlayFocusNode.hasPrimaryFocus, isTrue);
      });

      testWidgets(
        'focus goes back to game when overlays is removed',
        (tester) async {
          final gameFocusNode = FocusNode();
          final overlayFocusNode = FocusNode();

          final game = FlameGame();

          await tester.pumpWidget(
            GameWidget(
              focusNode: gameFocusNode,
              game: game,
              initialActiveOverlays: const ['some-overlay'],
              overlayBuilderMap: {
                'some-overlay': (buildContext, game) {
                  return Focus(
                    focusNode: overlayFocusNode,
                    child: const SizedBox.shrink(),
                  );
                },
              },
            ),
          );

          await game.toBeLoaded();
          await tester.pump();

          expect(overlayFocusNode.hasFocus, isFalse);
          expect(gameFocusNode.hasPrimaryFocus, isTrue);

          overlayFocusNode.requestFocus();
          await tester.pump();

          expect(overlayFocusNode.hasFocus, isTrue);
          expect(gameFocusNode.hasPrimaryFocus, isFalse);

          game.overlays.remove('some-overlay');

          await tester.pump();

          expect(overlayFocusNode.hasFocus, isFalse);
          expect(gameFocusNode.hasPrimaryFocus, isTrue);
        },
      );
    });
  });

  group('keyboard events', () {
    testWidgets('handles keys when game is KeyboardKeys', (tester) async {
      final game = _GameWithKeyboardEvents();

      await tester.pumpWidget(
        GameWidget(
          game: game,
        ),
      );

      await game.toBeLoaded();
      await tester.pump();

      await simulateKeyDownEvent(LogicalKeyboardKey.keyA);
      await tester.pump();

      expect(game.keyEvents, [LogicalKeyboardKey.keyA]);
    });

    testWidgets(
      'handles keys when focused regardless of being KeyboardKeys',
      (tester) async {
        final game = FlameGame();

        await tester.pumpWidget(
          GameWidget(
            game: game,
          ),
        );

        await game.toBeLoaded();
        await tester.pump();

        final handled = await simulateKeyDownEvent(LogicalKeyboardKey.keyA);

        expect(handled, isTrue);
      },
    );

    testWidgets('overlay handles keys', (tester) async {
      final overlayKeyEvents = <LogicalKeyboardKey>[];
      final overlayFocusNode = FocusNode(
        onKeyEvent: (_, keyEvent) {
          overlayKeyEvents.add(keyEvent.logicalKey);
          return KeyEventResult.ignored;
        },
      );

      final game = _GameWithKeyboardEvents();

      await tester.pumpWidget(
        GameWidget(
          autofocus: false,
          game: game,
          initialActiveOverlays: const ['some-overlay'],
          overlayBuilderMap: {
            'some-overlay': (buildContext, game) {
              return Focus(
                focusNode: overlayFocusNode,
                autofocus: true,
                child: const SizedBox.shrink(),
              );
            },
          },
        ),
      );

      await game.toBeLoaded();
      await tester.pump();

      expect(overlayFocusNode.hasPrimaryFocus, isTrue);
      await simulateKeyDownEvent(LogicalKeyboardKey.keyA);
      await tester.pump();

      expect(game.keyEvents, <KeyEvent>[]);
      expect(overlayKeyEvents, [LogicalKeyboardKey.keyA]);
    });
  });

  group('loading', () {
    testWidgets(
      'loading builder is shown until the whole component tree is loaded',
      (tester) async {
        final game = _SlowLoadingGame();
        await tester.pumpWidget(
          GameWidget(
            game: game,
            loadingBuilder: (_) => const Directionality(
              textDirection: TextDirection.ltr,
              child: Text('Loading'),
            ),
          ),
        );
        await game.toBeLoaded();
        await tester.pump();

        // The game's own onLoad has finished, but the child component is
        // still loading, so the game should not have started yet.
        expect(find.text('Loading'), findsOneWidget);
        expect(game.isAttached, isFalse);

        game.childLoadCompleter.complete();
        await tester.pump();

        // The grandchild only starts loading once the child has mounted, and
        // it should also be waited for.
        expect(find.text('Loading'), findsOneWidget);
        expect(game.isAttached, isFalse);

        game.grandChildLoadCompleter.complete();
        await tester.pump();
        await tester.pump();

        expect(find.text('Loading'), findsNothing);
        expect(game.isAttached, isTrue);
        final slowComponents = game.descendants().whereType<_SlowComponent>();
        expect(slowComponents.length, 2);
        expect(slowComponents.every((component) => component.isMounted), true);
      },
    );

    testWidgets(
      'removing a component that is stuck loading lets the game start',
      (tester) async {
        final game = _SlowLoadingGame();
        await tester.pumpWidget(
          GameWidget(
            game: game,
            loadingBuilder: (_) => const Directionality(
              textDirection: TextDirection.ltr,
              child: Text('Loading'),
            ),
          ),
        );
        await game.toBeLoaded();
        await tester.pump();

        expect(find.text('Loading'), findsOneWidget);

        // The slow component never finishes loading, but removing it should
        // unblock the game start.
        game.slowChild.removeFromParent();
        await tester.pump();
        await tester.pump();

        expect(find.text('Loading'), findsNothing);
        expect(game.isAttached, isTrue);
        expect(game.slowChild.isMounted, isFalse);
      },
    );

    testWidgets(
      'game swapped out while loading is never mounted',
      (tester) async {
        const key = Key('flame-game');
        final loadGate = Completer<void>();
        final slowGame = _GatedLoadGame(loadGate);
        await tester.pumpWidget(GameWidget(key: key, game: slowGame));

        final quickGame = FlameGame();
        await tester.pumpWidget(GameWidget(key: key, game: quickGame));
        expect(quickGame.isMounted, isTrue);

        loadGate.complete();
        await tester.pump();
        await tester.pump();

        expect(slowGame.isMounted, isFalse);
        expect(slowGame.onMountCount, 0);
        expect(quickGame.isAttached, isTrue);
      },
    );

    testWidgets(
      'swapping away and back during loading only mounts the game once',
      (tester) async {
        const key = Key('flame-game');
        final loadGate = Completer<void>();
        final slowGame = _GatedLoadGame(loadGate);
        await tester.pumpWidget(GameWidget(key: key, game: slowGame));

        final otherGame = FlameGame();
        await tester.pumpWidget(GameWidget(key: key, game: otherGame));
        await tester.pumpWidget(GameWidget(key: key, game: slowGame));

        loadGate.complete();
        await tester.pump();
        await tester.pump();

        expect(slowGame.isMounted, isTrue);
        expect(slowGame.onMountCount, 1);
        expect(slowGame.isAttached, isTrue);
      },
    );

    testWidgets(
      'game with a synchronously loaded tree starts fully mounted',
      (tester) async {
        final game = FlameGame(
          children: [
            Component(children: [Component()]),
          ],
        );
        await tester.pumpWidget(GameWidget(game: game));
        await game.toBeLoaded();
        await tester.pump();

        expect(game.isAttached, isTrue);
        expect(game.hasLifecycleEvents, isFalse);
        expect(
          game.descendants().every((component) => component.isMounted),
          isTrue,
        );
      },
    );
  });

  group('buildContext availability', () {
    testWidgets(
      'buildContext is available during onLoad',
      (tester) async {
        final game = _GameWithBuildContextCheck();
        await tester.pumpWidget(GameWidget(game: game));
        await game.toBeLoaded();
        await tester.pump();

        expect(
          game.buildContextDuringOnLoad,
          isNotNull,
          reason: 'buildContext should be available during onLoad',
        );
      },
    );

    testWidgets(
      'buildContext is available for child components during onLoad',
      (tester) async {
        final game = _GameWithComponentBuildContextCheck();
        await tester.pumpWidget(GameWidget(game: game));
        await game.toBeLoaded();
        await tester.pump();

        expect(
          game.component.buildContextDuringOnLoad,
          isNotNull,
          reason:
              'buildContext should be available to components during onLoad',
        );
      },
    );
  });
}

class _SlowComponent(final Completer<void> loadCompleter) extends Component {
  @override
  Future<void> onLoad() => loadCompleter.future;
}

class _SlowLoadingGame() extends FlameGame {
  final childLoadCompleter = Completer<void>();
  final grandChildLoadCompleter = Completer<void>();
  late final _SlowComponent slowChild;

  @override
  Future<void> onLoad() async {
    slowChild = _SlowComponent(childLoadCompleter)
      ..add(_SlowComponent(grandChildLoadCompleter));
    world.add(slowChild);
  }
}

class _GatedLoadGame(final Completer<void> loadGate) extends FlameGame {
  int onMountCount = 0;

  @override
  Future<void> onLoad() => loadGate.future;

  @override
  void onMount() {
    onMountCount++;
  }
}

class _GameWithBuildContextCheck() extends FlameGame {
  BuildContext? buildContextDuringOnLoad;

  @override
  Future<void> onLoad() async {
    buildContextDuringOnLoad = buildContext;
  }
}

class _ComponentWithBuildContextCheck() extends Component {
  BuildContext? buildContextDuringOnLoad;

  @override
  void onLoad() {
    buildContextDuringOnLoad = findGame()!.buildContext;
  }
}

class _GameWithComponentBuildContextCheck() extends FlameGame {
  final component = _ComponentWithBuildContextCheck();

  @override
  Future<void> onLoad() async {
    add(component);
  }
}
