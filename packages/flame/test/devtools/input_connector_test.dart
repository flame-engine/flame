import 'dart:convert';
import 'dart:math';

import 'package:flame/camera.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/src/devtools/connectors/camera_connector.dart';
import 'package:flame/src/devtools/connectors/input_connector.dart';
import 'package:flame/src/devtools/dev_tools_service.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Tapper() extends PositionComponent with TapCallbacks {
  this : super(position: Vector2(10, 10), size: Vector2(20, 20));

  final taps = <Vector2>[];

  @override
  void onTapUp(TapUpEvent event) => taps.add(event.localPosition);
}

class _Dragger() extends PositionComponent with DragCallbacks {
  this : super(size: Vector2(100, 100));

  int starts = 0;
  int updates = 0;
  int ends = 0;
  final dragged = Vector2.zero();

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    starts++;
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    updates++;
    dragged.add(event.localDelta);
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    ends++;
  }
}

class _Fingers() extends PositionComponent with DragCallbacks, ScaleCallbacks {
  this : super(size: Vector2(800, 600));

  final dragStarts = <Vector2>[];
  final dragEnds = <DragEndEvent>[];
  final positions = <int, Vector2>{};
  final updateTimes = <Duration>[];
  final scaleStarts = <Vector2>[];
  final scaleUpdates = <ScaleUpdateEvent>[];
  final scaleEnds = <ScaleEndEvent>[];
  int cancels = 0;

  @override
  void onDragStart(DragStartEvent event) {
    super.onDragStart(event);
    dragStarts.add(event.localPosition);
  }

  @override
  void onDragUpdate(DragUpdateEvent event) {
    positions[event.pointerId] = event.localEndPosition.clone();
    updateTimes.add(event.timestamp);
  }

  @override
  void onDragEnd(DragEndEvent event) {
    super.onDragEnd(event);
    dragEnds.add(event);
  }

  @override
  void onDragCancel(DragCancelEvent event) {
    super.onDragCancel(event);
    cancels++;
  }

  @override
  void onScaleStart(ScaleStartEvent event) {
    super.onScaleStart(event);
    scaleStarts.add(event.localPosition);
  }

  @override
  void onScaleUpdate(ScaleUpdateEvent event) => scaleUpdates.add(event);

  @override
  void onScaleEnd(ScaleEndEvent event) {
    super.onScaleEnd(event);
    scaleEnds.add(event);
  }
}

class _Scaler() extends PositionComponent with ScaleCallbacks {
  this : super(size: Vector2(800, 600));

  int updates = 0;

  @override
  void onScaleUpdate(ScaleUpdateEvent event) => updates++;
}

class _Scroller() extends PositionComponent with ScrollCallbacks {
  this : super(position: Vector2(10, 10), size: Vector2(20, 20));

  final scrolls = <(Vector2, Vector2)>[];

  @override
  void onScroll(ScrollEvent event) {
    scrolls.add((event.localPosition, event.scrollDelta));
  }
}

class _KeyGame() extends FlameGame with HasKeyboardHandlerComponents;

class _Listener() extends Component with KeyboardHandler {
  final events = <KeyEvent>[];
  final pressed = <Set<LogicalKeyboardKey>>[];

  @override
  bool onKeyEvent(KeyEvent event, Set<LogicalKeyboardKey> keysPressed) {
    events.add(event);
    pressed.add(keysPressed);
    return true;
  }
}

void main() {
  group('InputConnector', () {
    testWithFlameGame('taps the component at the position', (game) async {
      final tapper = _Tapper();
      await game.ensureAdd(tapper);

      expect(InputConnector.tap(game, const Offset(15, 20)), isNull);

      expect(tapper.taps, [Vector2(5, 10)]);
    });

    testWithFlameGame('reports when nothing handles taps', (game) async {
      expect(
        InputConnector.tap(game, Offset.zero),
        contains('TapCallbacks'),
      );
    });

    testWithFlameGame('drags across the component in steps', (game) async {
      final dragger = _Dragger();
      await game.ensureAdd(dragger);

      expect(
        await InputConnector.drag(
          game,
          const Offset(10, 10),
          const Offset(50, 10),
          steps: 4,
        ),
        isNull,
      );

      expect(dragger.starts, 1);
      expect(dragger.updates, 4);
      expect(dragger.ends, 1);
    });

    testWithFlameGame('reports when nothing handles drags', (game) async {
      expect(
        await InputConnector.drag(game, Offset.zero, Offset.zero),
        contains('DragCallbacks'),
      );
    });

    testWithGame('presses and releases a key', _KeyGame.new, (game) async {
      final listener = _Listener();
      await game.ensureAdd(listener);

      expect(
        InputConnector.pressKey(game, LogicalKeyboardKey.space),
        isNull,
      );

      expect(listener.events, [isA<KeyDownEvent>(), isA<KeyUpEvent>()]);
      expect(listener.events.first.logicalKey, LogicalKeyboardKey.space);
      expect(listener.pressed, [
        {LogicalKeyboardKey.space},
        <LogicalKeyboardKey>{},
      ]);
    });

    testWithGame('only presses a key down', _KeyGame.new, (game) async {
      final listener = _Listener();
      await game.ensureAdd(listener);

      InputConnector.pressKey(game, LogicalKeyboardKey.keyA, action: 'down');

      expect(listener.events, [isA<KeyDownEvent>()]);
      expect(listener.events.single.character, 'A');
    });

    testWithFlameGame('reports when the game ignores keys', (game) async {
      expect(
        InputConnector.pressKey(game, LogicalKeyboardKey.space),
        contains('HasKeyboardHandlerComponents'),
      );
    });
  });

  testWidgets('InputConnector hits the position in a game that is not in the '
      'corner of the app', (tester) async {
    final game = FlameGame();
    final tapper = _Tapper();
    final dragger = _Dragger()..position = Vector2(50, 0);
    game.addAll([tapper, dragger]);
    await tester.pumpWidget(
      Padding(
        padding: const EdgeInsets.only(left: 300, top: 200),
        child: GameWidget(game: game),
      ),
    );
    await tester.pump();
    await tester.pump();

    InputConnector.tap(game, const Offset(15, 20));
    expect(tapper.taps, [Vector2(5, 10)]);

    await InputConnector.drag(
      game,
      const Offset(60, 10),
      const Offset(90, 30),
    );
    expect(dragger.starts, 1);
    expect(dragger.updates, 10);
    expect(dragger.dragged.x, closeTo(30, 1e-3));
    expect(dragger.dragged.y, closeTo(20, 1e-3));
    expect(dragger.ends, 1);
  });

  group('InputConnector over time', () {
    Future<_Fingers> pumpFingers(WidgetTester tester, FlameGame game) async {
      final fingers = _Fingers();
      game.add(fingers);
      await tester.pumpWidget(GameWidget(game: game));
      await tester.pump();
      await tester.pump();
      return fingers;
    }

    testWidgets('spreads a drag over the duration', (tester) async {
      final game = FlameGame();
      final fingers = await pumpFingers(tester, game);

      final drag = InputConnector.drag(
        game,
        const Offset(100, 100),
        const Offset(400, 100),
        duration: const Duration(milliseconds: 500),
      );
      expect(fingers.dragStarts, [Vector2(100, 100)]);
      expect(fingers.positions, isEmpty);

      await tester.pump(const Duration(milliseconds: 250));
      expect(fingers.positions.values.single.x, closeTo(250, 6));
      expect(fingers.dragEnds, isEmpty);

      await tester.pump(const Duration(milliseconds: 251));
      expect(await drag, isNull);
      expect(fingers.updateTimes, hasLength(30));
      expect(fingers.updateTimes.last, const Duration(milliseconds: 500));
      expect(fingers.positions.values.single.x, closeTo(400, 1e-3));
      expect(fingers.dragEnds.single.velocity.x, closeTo(600, 1e-3));
      expect(fingers.dragEnds.single.velocity.y, closeTo(0, 1e-3));
    });

    testWidgets('keeps drags at the same time apart', (tester) async {
      final game = FlameGame();
      final fingers = await pumpFingers(tester, game);

      final drags = [
        for (final y in [100.0, 200.0])
          InputConnector.drag(
            game,
            Offset(0, y),
            Offset(100, y),
            steps: 2,
            duration: const Duration(milliseconds: 100),
          ),
      ];
      await tester.pump(const Duration(milliseconds: 101));
      await Future.wait(drags);

      expect(fingers.positions.values, [Vector2(100, 100), Vector2(100, 200)]);
      expect(fingers.dragEnds, hasLength(2));
    });

    testWidgets('cancels the drag when the game is removed', (tester) async {
      final game = FlameGame();
      final fingers = await pumpFingers(tester, game);

      final drag = InputConnector.drag(
        game,
        const Offset(100, 100),
        const Offset(400, 100),
        duration: const Duration(milliseconds: 500),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));

      expect(await drag, contains('was removed'));
      expect(fingers.dragEnds, isEmpty);
      expect(fingers.cancels, 1);
    });

    testWidgets('ends a rotation with the velocity of the fingers', (
      tester,
    ) async {
      final game = FlameGame();
      final fingers = _Fingers();
      game.add(fingers);
      await tester.pumpWidget(GameWidget(game: game));
      await tester.pump();
      await tester.pump();

      // The fingers are 300 pixels apart, and end up where they started.
      final pinch = InputConnector.pinch(
        game,
        const Offset(400, 300),
        rotation: 2 * pi,
        duration: const Duration(seconds: 1),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(await pinch, isNull);

      expect(fingers.dragEnds, hasLength(2));
      for (final end in fingers.dragEnds) {
        expect(end.velocity.length, closeTo(2 * pi * 150, 0.1));
      }
    });

    testWidgets('pinches over the duration', (tester) async {
      final game = FlameGame();
      final fingers = await pumpFingers(tester, game);

      final pinch = InputConnector.pinch(
        game,
        const Offset(400, 300),
        scale: 2,
        move: const Offset(100, 0),
        steps: 4,
        duration: const Duration(milliseconds: 200),
      );
      await tester.pump(const Duration(milliseconds: 101));
      expect(fingers.scaleUpdates.map((event) => event.scale), [1.25, 1.5]);
      expect(fingers.scaleEnds, isEmpty);

      await tester.pump(const Duration(milliseconds: 100));
      expect(await pinch, isNull);
      expect(fingers.scaleEnds.single.velocity.x, closeTo(500, 1e-3));
    });
  });

  group('InputConnector.pinch', () {
    testWithFlameGame('scales, rotates and drags two fingers', (game) async {
      final fingers = _Fingers();
      await game.ensureAdd(fingers);

      expect(
        await InputConnector.pinch(
          game,
          const Offset(400, 300),
          scale: 0.5,
          rotation: pi / 2,
          move: const Offset(20, 0),
          steps: 2,
        ),
        isNull,
      );

      expect(fingers.scaleStarts, [Vector2(400, 300)]);
      expect(fingers.scaleUpdates.map((event) => event.scale), [0.75, 0.5]);
      final last = fingers.scaleUpdates.last;
      expect(last.rotation, closeTo(pi / 2, 1e-6));
      expect(last.horizontalScale, closeTo(0.5, 1e-6));
      expect(last.verticalScale, closeTo(0.5, 1e-6));
      expect(last.focalPointDelta.x, closeTo(10, 1e-3));
      expect(last.pointerCount, 2);
      expect(fingers.scaleEnds.single.velocity, Vector2.zero());

      expect(fingers.dragStarts, hasLength(2));
      expect(
        fingers.dragStarts.first.distanceTo(fingers.dragStarts.last),
        closeTo(300, 1e-3),
      );
      final [first, second] = fingers.positions.values.toList();
      expect(first.distanceTo(second), closeTo(150, 1e-3));
      expect(((first + second) / 2).x, closeTo(420, 1e-3));
      expect(fingers.dragEnds, hasLength(2));
    });

    testWithFlameGame('works without components that drag', (game) async {
      final scaler = _Scaler();
      await game.ensureAdd(scaler);

      expect(
        await InputConnector.pinch(game, const Offset(400, 300), scale: 3),
        isNull,
      );
      expect(scaler.updates, 10);
      expect(
        await InputConnector.drag(game, Offset.zero, Offset.zero),
        contains('DragCallbacks'),
      );
    });

    testWithFlameGame('reports when nothing handles it', (game) async {
      expect(
        await InputConnector.pinch(game, Offset.zero, scale: 2),
        contains('ScaleCallbacks'),
      );
    });
  });

  group('InputConnector.scroll', () {
    testWithFlameGame('scrolls the component at the position', (game) async {
      final scroller = _Scroller();
      await game.ensureAdd(scroller);

      InputConnector.scroll(
        game,
        const Offset(15, 20),
        const Offset(0, -40),
      );
      InputConnector.scroll(game, const Offset(100, 100), const Offset(0, 1));

      expect(scroller.scrolls, [(Vector2(5, 10), Vector2(0, -40))]);
    });

    testWithFlameGame('reports when nothing handles it', (game) async {
      expect(
        InputConnector.scroll(game, Offset.zero, Offset.zero),
        contains('ScrollCallbacks'),
      );
    });
  });

  group('InputConnector service extensions', () {
    Future<(Map<String, dynamic>?, String?)> call(
      String extension,
      FlameGame game,
      Map<String, String> parameters,
    ) async {
      final response = await DevToolsService.instance.connectors
          .whereType<InputConnector>()
          .single
          .gameExtensions['ext.flame_devtools.$extension']!(game, parameters);
      final result = response.result;
      return (
        result == null ? null : json.decode(result) as Map<String, dynamic>,
        response.errorDetail,
      );
    }

    Future<(FlameGame, _Tapper)> pumpGame(WidgetTester tester) async {
      final game = FlameGame();
      final tapper = _Tapper();
      game.add(tapper);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Navigator(
            onGenerateRoute: (_) => PageRouteBuilder<void>(
              pageBuilder: (_, _, _) => GameWidget(game: game),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      return (game, tapper);
    }

    testWidgets('sends input that nothing blocks', (tester) async {
      final (game, tapper) = await pumpGame(tester);

      final (result, _) = await call('tap', game, {
        'x': '15',
        'y': '20',
        'hitTest': 'true',
      });

      expect(result, {'success': true, 'blockedBy': null});
      expect(tapper.taps, hasLength(1));
    });

    testWidgets('reports the modal barrier that covers the game', (
      tester,
    ) async {
      final (game, tapper) = await pumpGame(tester);
      showGeneralDialog<void>(
        context: tester.element(find.byType(GameWidget<FlameGame>)),
        pageBuilder: (_, _, _) => const Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(height: 200, child: Text('Sheet')),
        ),
      ).ignore();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      final (result, _) = await call('tap', game, {'x': '15', 'y': '20'});
      expect(result, {'success': true, 'blockedBy': 'ModalBarrier'});
      expect(tapper.taps, hasLength(1));

      final (blocked, error) = await call('tap', game, {
        'x': '15',
        'y': '20',
        'hitTest': 'true',
      });
      expect(blocked, isNull);
      expect(error, contains('Nothing was sent'));
      expect(error, contains('ModalBarrier'));
      expect(tapper.taps, hasLength(1));
    });

    testWidgets('reports the widget of the app that covers the game', (
      tester,
    ) async {
      final game = FlameGame();
      game.add(_Tapper());
      await tester.pumpWidget(
        GameWidget(
          game: game,
          overlayBuilderMap: {
            'button': (_, _) => const Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 50,
                height: 50,
                child: Listener(behavior: HitTestBehavior.opaque),
              ),
            ),
          },
          initialActiveOverlays: const ['button'],
        ),
      );
      await tester.pump();
      await tester.pump();

      final (onButton, _) = await call('tap', game, {'x': '15', 'y': '20'});
      expect(onButton, containsPair('blockedBy', 'Listener'));
      final (next, _) = await call('tap', game, {'x': '60', 'y': '20'});
      expect(next, containsPair('blockedBy', null));
    });

    testWidgets('reports a widget in the game that handles the input', (
      tester,
    ) async {
      final game = FlameGame()
        ..add(_Tapper()..size = Vector2.all(500))
        ..add(_Dragger()..size = Vector2.all(500))
        ..add(
          WidgetComponent(
            size: Vector2.all(50),
            priority: 1,
            widget: GestureDetector(
              onTap: () {},
              behavior: HitTestBehavior.opaque,
            ),
          ),
        )
        ..add(
          WidgetComponent(
            size: Vector2.all(50),
            position: Vector2(100, 0),
            priority: 1,
            widget: const ColoredBox(color: Color(0xffffffff)),
          ),
        );
      await tester.pumpWidget(GameWidget(game: game));
      await tester.pump();
      await tester.pump();

      final (onButton, _) = await call('tap', game, {'x': '15', 'y': '20'});
      expect(onButton, containsPair('blockedBy', 'GestureDetector'));
      final (onBox, _) = await call('tap', game, {'x': '115', 'y': '20'});
      expect(onBox, containsPair('blockedBy', null));
      // A drag that starts on the button is not a tap, so the game gets it.
      final (drag, _) = await call('drag', game, {
        'fromX': '15',
        'fromY': '20',
        'toX': '90',
        'toY': '20',
      });
      expect(drag, containsPair('blockedBy', null));
    });

    testWidgets('ignores a translucent widget unless it handles the input', (
      tester,
    ) async {
      Future<Object?> blockedByWith(Widget overlay) async {
        final game = FlameGame()..add(_Tapper());
        await tester.pumpWidget(
          GameWidget(
            key: UniqueKey(),
            game: game,
            overlayBuilderMap: {'overlay': (_, _) => overlay},
            initialActiveOverlays: const ['overlay'],
          ),
        );
        await tester.pump();
        await tester.pump();
        final (result, _) = await call('tap', game, {'x': '15', 'y': '20'});
        return result!['blockedBy'];
      }

      expect(
        await blockedByWith(
          const Listener(behavior: HitTestBehavior.translucent),
        ),
        isNull,
      );
      expect(
        await blockedByWith(
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () {},
          ),
        ),
        'GestureDetector',
      );
    });

    testWidgets('reports a position that is outside of the app', (
      tester,
    ) async {
      final (game, _) = await pumpGame(tester);

      final (result, _) = await call('tap', game, {'x': '-15', 'y': '20'});

      expect(result, containsPair('blockedBy', 'nothing'));
    });

    testWidgets('validates the parameters', (tester) async {
      final (game, _) = await pumpGame(tester);

      Future<void> expectError(
        String extension,
        Map<String, String> parameters,
        String message,
      ) async {
        final (_, error) = await call(extension, game, parameters);
        expect(error, contains(message));
      }

      const drag = {'fromX': '1', 'fromY': '1', 'toX': '2', 'toY': '2'};
      await expectError('drag', {...drag, 'steps': '0'}, 'steps');
      await expectError('drag', {...drag, 'duration': '-1'}, 'duration');
      const position = {'x': '1', 'y': '1'};
      await expectError('pinch', {...position, 'scale': '0'}, 'scale');
      await expectError('pinch', {...position, 'rotation': 'x'}, 'rotation');
      await expectError('pinch', {...position, 'moveX': 'x'}, 'moveX');
      await expectError('scroll', position, 'deltaX');
      await expectError('getWorldCanvasPosition', {'x': '1'}, 'y parameters');
    });
  });

  group('InputConnector.canvasPositionOfWorldPoint', () {
    testWithFlameGame('goes through the camera', (game) async {
      game.camera.viewfinder
        ..position = Vector2(1000, 500)
        ..zoom = 2;

      final (:camera, :error) = CameraConnector.findCamera(game, null);
      expect(error, isNull);
      final (:position, error: _) = InputConnector.canvasPositionOfWorldPoint(
        game,
        Vector2(1010, 520),
        camera: camera!,
      );

      expect(position, const Offset(420, 340));
    });

    testWithFlameGame('reports a point that is off screen', (game) async {
      final (:position, :error) = InputConnector.canvasPositionOfWorldPoint(
        game,
        Vector2(1010, 520),
        camera: game.camera,
      );

      expect(position, isNull);
      expect(error, contains('world position 1010.0,520.0 is not visible'));
    });
  });

  group('InputConnector.canvasPositionOf', () {
    Offset? positionOf(
      FlameGame game,
      Component component, {
      Anchor anchor = Anchor.center,
    }) {
      return InputConnector.canvasPositionOf(
        game,
        component,
        anchor: anchor,
      ).position;
    }

    String? errorOf(FlameGame game, Component component) {
      return InputConnector.canvasPositionOf(game, component).error;
    }

    void expectOffset(Offset? actual, Offset expected) {
      expect(actual, isNotNull);
      expect(actual!.dx, closeTo(expected.dx, 1e-4));
      expect(actual.dy, closeTo(expected.dy, 1e-4));
    }

    testWithFlameGame('finds a component on the game', (game) async {
      final tapper = _Tapper();
      await game.ensureAdd(tapper);

      expect(positionOf(game, tapper), const Offset(20, 20));
      expect(
        positionOf(game, tapper, anchor: Anchor.topLeft),
        const Offset(10, 10),
      );
      expect(
        positionOf(game, tapper, anchor: const Anchor(1, 0.25)),
        const Offset(30, 15),
      );
    });

    testWithFlameGame('goes through rotated parents', (game) async {
      final child = PositionComponent(
        position: Vector2(10, 0),
        size: Vector2(4, 4),
      );
      final parent = PositionComponent(
        position: Vector2(100, 100),
        angle: pi / 2,
        children: [child],
      );
      await game.ensureAdd(parent);

      expectOffset(positionOf(game, child), const Offset(98, 112));
    });

    testWithFlameGame(
      'finds a component in the world through a moved and zoomed camera',
      (game) async {
        final tapper = _Tapper()..position = Vector2(110, 60);
        await game.world.ensureAdd(tapper);
        game.camera.viewfinder
          ..position = Vector2(100, 50)
          ..zoom = 2;
        game.update(0);

        final position = positionOf(game, tapper);
        expectOffset(position, const Offset(440, 340));

        expect(InputConnector.tap(game, position!), isNull);
        expect(tapper.taps.single.x, closeTo(10, 1e-4));
        expect(tapper.taps.single.y, closeTo(10, 1e-4));
      },
    );

    testWithFlameGame('finds a component through a rotated camera', (
      game,
    ) async {
      final tapper = _Tapper()..position = Vector2(30, -20);
      await game.world.ensureAdd(tapper);
      game.camera.viewfinder
        ..position = Vector2(20, -10)
        ..zoom = 1.5
        ..angle = pi / 3;
      game.update(0);

      final expected = game.camera.localToGlobal(tapper.absoluteCenter);
      expectOffset(positionOf(game, tapper), expected.toOffset());

      expect(InputConnector.tap(game, positionOf(game, tapper)!), isNull);
      expect(tapper.taps.single.x, closeTo(10, 1e-4));
      expect(tapper.taps.single.y, closeTo(10, 1e-4));
    });

    testWithFlameGame('finds a component on the viewfinder', (game) async {
      final component = PositionComponent(
        position: Vector2(110, 60),
        size: Vector2(10, 10),
      );
      await game.camera.viewfinder.ensureAdd(component);
      game.camera.viewfinder
        ..position = Vector2(100, 50)
        ..zoom = 2;
      game.update(0);

      expectOffset(positionOf(game, component), const Offset(430, 330));
    });

    testWithFlameGame(
      'finds a component on a fixed resolution viewport',
      (game) async {
        game.camera = CameraComponent.withFixedResolution(
          world: game.world,
          width: 400,
          height: 300,
        );
        await game.ready();
        final component = PositionComponent(
          position: Vector2(50, 60),
          size: Vector2(20, 20),
        );
        await game.camera.viewport.ensureAdd(component);
        final worldComponent = PositionComponent(size: Vector2(10, 10));
        await game.world.ensureAdd(worldComponent);

        expectOffset(positionOf(game, component), const Offset(120, 140));
        expectOffset(positionOf(game, worldComponent), const Offset(410, 310));
      },
    );

    testWithFlameGame('reports components without a position', (game) async {
      final component = Component();
      await game.ensureAdd(component);

      expect(errorOf(game, component), contains('not a PositionComponent'));
    });

    testWithFlameGame('reports components off screen', (game) async {
      final outside = PositionComponent(
        position: Vector2(-100, 10),
        size: Vector2(10, 10),
      );
      final inWorld = PositionComponent(
        position: Vector2(1000, 0),
        size: Vector2(10, 10),
      );
      await game.ensureAdd(outside);
      await game.world.ensureAdd(inWorld);

      expect(errorOf(game, outside), contains('not visible'));
      expect(errorOf(game, inWorld), contains('it is at 1405.0,305.0'));
    });

    testWithFlameGame('reports components clipped by the viewport', (
      game,
    ) async {
      game.camera = CameraComponent(
        world: game.world,
        viewport: CircularViewport(100),
      );
      await game.ready();
      final component = PositionComponent(
        position: Vector2(90, 90),
        size: Vector2(10, 10),
      );
      await game.world.ensureAdd(component);

      expect(errorOf(game, component), contains('not visible'));
    });

    testWithFlameGame('reports worlds that no camera shows', (game) async {
      final world = World();
      final component = PositionComponent(size: Vector2(10, 10));
      await game.ensureAdd(world);
      await world.ensureAdd(component);

      expect(errorOf(game, component), contains('no camera'));
    });

    testWithFlameGame('uses another camera that shows the world', (
      game,
    ) async {
      final world = World();
      final camera = CameraComponent(world: world)
        ..viewport.position = Vector2(100, 0)
        ..viewfinder.anchor = Anchor.topLeft;
      final component = PositionComponent(size: Vector2(10, 10));
      await game.ensureAddAll([world, camera]);
      await world.ensureAdd(component);

      expectOffset(positionOf(game, component), const Offset(105, 5));
    });
    testWithFlameGame(
      'taps a component through a fixed resolution viewport and a moved, '
      'zoomed and rotated camera',
      (game) async {
        game.camera = CameraComponent.withFixedResolution(
          world: game.world,
          width: 300,
          height: 400,
        );
        await game.ready();
        game.camera.viewfinder
          ..position = Vector2(20, -10)
          ..zoom = 1.7
          ..angle = 0.7;
        final tapper = _Tapper();
        await game.world.ensureAdd(tapper);

        final position = positionOf(
          game,
          tapper,
          anchor: const Anchor(0.25, 0.75),
        );
        expect(InputConnector.tap(game, position!), isNull);
        expect(tapper.taps.single.x, closeTo(5, 1e-4));
        expect(tapper.taps.single.y, closeTo(15, 1e-4));
      },
    );

    testWithFlameGame('taps a component through a moved viewport', (
      game,
    ) async {
      game.camera = CameraComponent(
        world: game.world,
        viewport: FixedSizeViewport(300, 200)
          ..position = Vector2(500, 400)
          ..anchor = Anchor.center,
      );
      await game.ready();
      game.camera.viewfinder.angle = 0.7;
      final tapper = _Tapper();
      await game.world.ensureAdd(tapper);

      expect(InputConnector.tap(game, positionOf(game, tapper)!), isNull);
      expect(tapper.taps.single.x, closeTo(10, 1e-4));
      expect(tapper.taps.single.y, closeTo(10, 1e-4));
    });

    testWithFlameGame('taps a component through a camera in a world', (
      game,
    ) async {
      final world = World();
      final camera = CameraComponent(
        world: world,
        viewport: FixedSizeViewport(300, 200)..position = Vector2(10, 20),
      );
      await game.ensureAdd(world);
      await game.world.ensureAdd(camera);
      camera.viewfinder.zoom = 1.5;
      game.camera.viewfinder.angle = 0.1;
      final tapper = _Tapper();
      await world.ensureAdd(tapper);

      expect(InputConnector.tap(game, positionOf(game, tapper)!), isNull);
      expect(tapper.taps.single.x, closeTo(10, 1e-4));
      expect(tapper.taps.single.y, closeTo(10, 1e-4));
    });

    testWithFlameGame('finds a component on the backdrop', (game) async {
      game.camera = CameraComponent.withFixedResolution(
        world: game.world,
        width: 300,
        height: 400,
      );
      await game.ready();
      final component = PositionComponent(
        position: Vector2(10, 10),
        size: Vector2(20, 20),
      );
      await game.camera.backdrop.ensureAdd(component);

      expectOffset(positionOf(game, component), const Offset(205, 30));
    });

    testWithFlameGame('reports components on the camera', (game) async {
      final component = PositionComponent(size: Vector2(10, 10));
      await game.camera.ensureAdd(component);

      expect(errorOf(game, component), contains('not visible'));
    });

    testWithFlameGame('reports worlds only shown from within', (game) async {
      final world = World();
      final component = PositionComponent(size: Vector2(10, 10));
      await game.ensureAdd(world);
      await world.ensureAddAll([CameraComponent(world: world), component]);

      expect(errorOf(game, component), contains('no camera'));
    });
  });

  group('InputConnector.parseAnchor', () {
    test('parses names and fractions', () {
      expect(InputConnector.parseAnchor(null), Anchor.center);
      expect(InputConnector.parseAnchor('topLeft'), Anchor.topLeft);
      expect(InputConnector.parseAnchor('bottomright'), Anchor.bottomRight);
      expect(InputConnector.parseAnchor('0.25,1'), const Anchor(0.25, 1));
    });

    test('returns null for invalid anchors', () {
      expect(InputConnector.parseAnchor('middle'), isNull);
      expect(InputConnector.parseAnchor('1,2,3'), isNull);
      expect(InputConnector.parseAnchor('a,b'), isNull);
    });
  });

  group('InputConnector.findLogicalKey', () {
    test('finds keys by name, letter and label', () {
      expect(
        InputConnector.findLogicalKey('arrowLeft'),
        LogicalKeyboardKey.arrowLeft,
      );
      expect(
        InputConnector.findLogicalKey('Arrow Left'),
        LogicalKeyboardKey.arrowLeft,
      );
      expect(
        InputConnector.findLogicalKey('arrow_left'),
        LogicalKeyboardKey.arrowLeft,
      );
      expect(InputConnector.findLogicalKey('space'), LogicalKeyboardKey.space);
      expect(InputConnector.findLogicalKey('a'), LogicalKeyboardKey.keyA);
      expect(InputConnector.findLogicalKey('keyA'), LogicalKeyboardKey.keyA);
      expect(InputConnector.findLogicalKey('1'), LogicalKeyboardKey.digit1);
      expect(InputConnector.findLogicalKey('F5'), LogicalKeyboardKey.f5);
    });

    test('returns null for unknown keys', () {
      expect(InputConnector.findLogicalKey(''), isNull);
      expect(InputConnector.findLogicalKey('banana'), isNull);
    });
  });
}
