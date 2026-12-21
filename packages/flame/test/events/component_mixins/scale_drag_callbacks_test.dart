import 'dart:math';

import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'input_test_helper.dart';

void main() {
  group('ScaleAndDragCallbacks', () {
    testWithFlameGame(
      '''make sure adding a component with both scale and drag mixins
      adds a MultiDragScaleDispatcher''',
      (game) async {
        game.add(ScaleDragCallbacksComponent());
        await game.ready();
        expect(game.children.toList()[2], isA<MultiDragScaleDispatcher>());
      },
    );
  });

  testWithFlameGame(
    '''scale and drag events start, update and end on component 
  with both scale and drag mixins ''',
    (game) async {
      final component = ScaleDragCallbacksComponent()
        ..x = 10
        ..y = 10
        ..width = 10
        ..height = 10;
      await game.ensureAdd(component);
      final scaleCallback = game.firstChild<ScaleCallbacks>()!;
      final dragCallback = game.firstChild<DragCallbacks>()!;

      scaleCallback.onScaleStart(
        createScaleStartEvents(
          game: game,
          localFocalPoint: const Offset(12, 12),
          focalPoint: const Offset(12, 12),
        ),
      );
      expect(component.scaleStartEvent, 1);
      expect(component.scaleUpdateEvent, 0);
      expect(component.scaleEndEvent, 0);

      scaleCallback.onScaleUpdate(
        createScaleUpdateEvents(
          game: game,
          localFocalPoint: const Offset(15, 15),
          focalPoint: const Offset(15, 15),
        ),
      );

      expect(game.containsLocalPoint(Vector2(9, 9)), isTrue);
      expect(component.scaleUpdateEvent, equals(1));

      scaleCallback.onScaleEnd(ScaleEndEvent(1, ScaleEndDetails()));
      expect(component.scaleEndEvent, equals(1));

      dragCallback.onDragStart(
        createDragStartEvents(
          game: game,
          localPosition: const Offset(12, 12),
          globalPosition: const Offset(12, 12),
        ),
      );
      expect(component.dragStartEvent, 1);
      expect(component.dragUpdateEvent, 0);
      expect(component.dragEndEvent, 0);

      dragCallback.onDragUpdate(
        createDragUpdateEvents(
          game: game,
          localPosition: const Offset(15, 15),
          globalPosition: const Offset(15, 15),
        ),
      );

      expect(game.containsLocalPoint(Vector2(9, 9)), isTrue);
      expect(component.dragUpdateEvent, equals(1));

      dragCallback.onDragEnd(DragEndEvent(1, DragEndDetails()));
      expect(component.dragEndEvent, equals(1));
    },
  );

  testWithFlameGame(
    'removed dragged component receives cancel on update and clears state',
    (game) async {
      final component = ScaleDragCallbacksComponent()
        ..x = 10
        ..y = 10
        ..width = 10
        ..height = 10;
      await game.ensureAdd(component);
      final dispatcher = game.firstChild<MultiDragScaleDispatcher>()!;

      dispatcher.onDragStart(
        createDragStartEvents(
          game: game,
          localPosition: const Offset(12, 12),
          globalPosition: const Offset(12, 12),
        ),
      );
      expect(component.isDragged, isTrue);

      game.remove(component);
      await game.ready();

      dispatcher.onDragUpdate(
        createDragUpdateEvents(
          game: game,
          localPosition: const Offset(15, 15),
          globalPosition: const Offset(15, 15),
        ),
      );

      expect(component.dragCancelEvent, equals(1));
      // onDragCancel no longer delegates to onDragEnd.
      expect(component.dragEndEvent, equals(0));
      expect(component.isDragged, isFalse);

      dispatcher.onDragEnd(DragEndEvent(1, DragEndDetails()));
      expect(component.dragCancelEvent, equals(1));
      expect(component.dragEndEvent, equals(0));
    },
  );

  testWithFlameGame(
    'removed scale component receives scale end on update and clears state',
    (game) async {
      final component = ScaleDragCallbacksComponent()
        ..x = 10
        ..y = 10
        ..width = 10
        ..height = 10;
      await game.ensureAdd(component);
      final dispatcher = game.firstChild<MultiDragScaleDispatcher>()!;

      dispatcher.onScaleStart(
        createScaleStartEvents(
          game: game,
          localFocalPoint: const Offset(12, 12),
          focalPoint: const Offset(12, 12),
        ),
      );
      expect(component.isScaling, isTrue);

      game.remove(component);
      await game.ready();

      dispatcher.onScaleUpdate(
        createScaleUpdateEvents(
          game: game,
          localFocalPoint: const Offset(15, 15),
          focalPoint: const Offset(15, 15),
        ),
      );

      expect(component.scaleEndEvent, equals(1));
      expect(component.isScaling, isFalse);

      dispatcher.onScaleEnd(ScaleEndEvent(1, ScaleEndDetails()));
      expect(component.scaleEndEvent, equals(1));
    },
  );

  testWithFlameGame(
    'onDragCancel is routed to components that received onDragStart',
    (game) async {
      final component = ScaleDragCallbacksComponent()
        ..x = 10
        ..y = 10
        ..width = 10
        ..height = 10;
      await game.ensureAdd(component);
      final dispatcher = game.firstChild<MultiDragScaleDispatcher>()!;

      dispatcher.onDragStart(
        createDragStartEvents(
          game: game,
          localPosition: const Offset(12, 12),
          globalPosition: const Offset(12, 12),
        ),
      );
      expect(component.dragStartEvent, equals(1));
      expect(component.dragCancelEvent, equals(0));

      dispatcher.onDragCancel(DragCancelEvent(1));
      expect(component.dragCancelEvent, equals(1));
      // onDragCancel no longer delegates to onDragEnd.
      expect(component.dragEndEvent, equals(0));
      expect(component.isDragged, isFalse);

      // record removed after cancel; subsequent end for same pointer is a no-op
      dispatcher.onDragEnd(DragEndEvent(1, DragEndDetails()));
      expect(component.dragEndEvent, equals(0));
    },
  );

  testWithFlameGame(
    'scale and drag events update not called without onStart',
    (game) async {
      final component = ScaleDragCallbacksComponent()
        ..x = 10
        ..y = 10
        ..width = 10
        ..height = 10;
      await game.ensureAdd(component);
      final dispatcher = game.firstChild<MultiDragScaleDispatcher>()!;
      expect(component.scaleStartEvent, equals(0));
      expect(component.scaleUpdateEvent, equals(0));

      dispatcher.onScaleUpdate(
        createScaleUpdateEvents(
          game: game,
          localFocalPoint: const Offset(15, 15),
          focalPoint: const Offset(15, 15),
        ),
      );
      expect(component.scaleUpdateEvent, equals(0));
      expect(component.dragStartEvent, equals(0));
      expect(component.dragUpdateEvent, equals(0));

      dispatcher.onDragUpdate(
        createDragUpdateEvents(
          game: game,
          localPosition: const Offset(15, 15),
          globalPosition: const Offset(15, 15),
        ),
      );
      expect(component.dragUpdateEvent, equals(0));
    },
  );

  testWidgets('scale and drag correctly registered handled event', (
    tester,
  ) async {
    final component = ScaleDragCallbacksComponent()
      ..x = 100
      ..y = 100
      ..width = 150
      ..height = 150;
    final game = FlameGame(children: [component]);

    await tester.pumpWidget(GameWidget(game: game));
    await tester.pump();

    await tester.zoomFrom(
      startLocation1: const Offset(180, 150),
      offset1: const Offset(15, 2),
      startLocation2: const Offset(120, 150),
      offset2: const Offset(-15, -2),
    );
    await tester.pump();
    await tester.pump();

    expect(game.children.length, equals(4));
    expect(component.isMounted, isTrue);

    expect(component.scaleStartEvent, equals(1));
    expect(component.scaleUpdateEvent, greaterThan(0));
    expect(component.scaleEndEvent, equals(1));

    expect(component.dragStartEvent, equals(2));
    expect(component.dragUpdateEvent, greaterThan(0));
    expect(component.dragEndEvent, equals(2));
    expect(component.dragCancelEvent, equals(0));
  });

  testWidgets(
    'scale and outside of component is not registered as handled',
    (tester) async {
      final component = ScaleDragCallbacksComponent()..size = Vector2.all(100);
      final game = FlameGame(children: [component]);
      await tester.pumpWidget(GameWidget(game: game));
      await tester.pump();
      await tester.pump();
      expect(component.isMounted, isTrue);

      await tester.zoomFrom(
        startLocation1: const Offset(250, 200),
        offset1: const Offset(15, 2),
        startLocation2: const Offset(150, 200),
        offset2: const Offset(-15, -2),
      );

      expect(component.scaleStartEvent, equals(0));
      expect(component.scaleUpdateEvent, equals(0));
      expect(component.scaleEndEvent, equals(0));
      expect(component.dragStartEvent, equals(0));
      expect(component.dragUpdateEvent, equals(0));
      expect(component.dragEndEvent, equals(0));
    },
  );

  testWithGame(
    'make sure the FlameGame can registers Scale and Drag Callbacks on itself',
    ScaleDragCallbacksGame.new,
    (game) async {
      expect(game.children.length, equals(3));
      expect(game.children.elementAt(1), isA<MultiDragScaleDispatcher>());
    },
  );

  testWidgets(
    'scale and drag correctly registered handled event directly on FlameGame',
    (tester) async {
      final game = ScaleDragCallbacksGame()..onGameResize(Vector2.all(300));
      await tester.pumpWidget(GameWidget(game: game));
      await tester.pump();
      await tester.pump();
      expect(game.children.length, equals(3));
      expect(game.isMounted, isTrue);
      await tester.pump();
      await tester.pump();

      await tester.zoomFrom(
        startLocation1: const Offset(50, 100),
        offset1: const Offset(15, 2),
        startLocation2: const Offset(150, 100),
        offset2: const Offset(-15, -2),
      );

      expect(game.scaleStartEvent, equals(1));
      expect(game.scaleUpdateEvent, greaterThan(0));
      expect(game.scaleEndEvent, equals(1));
      expect(game.dragStartEvent, equals(2));
      expect(game.dragUpdateEvent, greaterThan(0));
      expect(game.dragEndEvent, equals(2));
      expect(game.dragCancelEvent, equals(0));
    },
  );

  testWidgets(
    'isScaling and isDragged is changed',
    (tester) async {
      final component = ScaleDragCallbacksComponent()
        ..size = Vector2.all(100)
        ..x = 100
        ..y = 100;

      final game = FlameGame(children: [component]);
      await tester.pumpWidget(GameWidget(game: game));
      await tester.pump();
      await tester.pump();

      // Inside component
      await tester.zoomFrom(
        startLocation1: const Offset(180, 100),
        offset1: const Offset(15, 2),
        startLocation2: const Offset(120, 100),
        offset2: const Offset(-15, -2),
      );

      expect(component.isScaledStateChange, equals(2));
      expect(component.isDraggedStateChange, equals(2));

      // Outside component
      await tester.zoomFrom(
        startLocation1: const Offset(330, 300),
        offset1: const Offset(15, 2),
        startLocation2: const Offset(270, 300),
        offset2: const Offset(-15, -2),
      );

      expect(component.isScaledStateChange, equals(2));
      expect(component.isDraggedStateChange, equals(2));
    },
  );

  group('HasScaleAndDragMixins', () {
    testWidgets(
      'scale and drag events does not affect more than one component',
      (tester) async {
        var nEvents = 0;
        final game = FlameGame(
          children: [
            ScaleDragWithCallbacksComponent(
              size: Vector2.all(100),
              onScaleStart: (e) => nEvents++,
              onScaleUpdate: (e) => nEvents++,
              onScaleEnd: (e) => nEvents++,
              onDragStart: (e) => nEvents++,
              onDragEnd: (e) => nEvents++,
              onDragUpdate: (e) => nEvents++,
            ),
            SimpleScaleDragCallbacksComponent(size: Vector2.all(200))
              ..priority = 10,
          ],
        );
        await tester.pumpWidget(GameWidget(game: game));
        await tester.pump();
        await tester.pump();
        await tester.zoomFrom(
          startLocation1: const Offset(80, 50),
          offset1: const Offset(15, 2),
          startLocation2: const Offset(20, 50),
          offset2: const Offset(-15, -2),
        );
        expect(nEvents, 0);
      },
    );

    testWidgets(
      'scale and drag event can move outside the component bounds and fire',
      (tester) async {
        var nScaleEvents = 0;
        var nDragEvents = 0;
        const intervals = 50;
        final component = ScaleDragWithCallbacksComponent(
          size: Vector2.all(30),
          position: Vector2.all(100),
          onScaleUpdate: (e) => nScaleEvents++,
          onDragUpdate: (e) => nDragEvents++,
        );
        final game = FlameGame(
          children: [component],
        );
        await tester.pumpWidget(GameWidget(game: game));
        await tester.pump();

        const center = Offset(115, 115);
        await tester.timedZoomFrom(
          center.translate(-10, 0),
          const Offset(-30, 0),
          center.translate(10, 0),
          const Offset(30, 0),
          const Duration(milliseconds: 300),
          intervals: intervals,
        );
        expect(nScaleEvents, intervals * 2 - 1);
        expect(nDragEvents, intervals * 2 + 2);
      },
    );

    testWidgets(
      'two fingers on different components both receive drag updates',
      (tester) async {
        var nDragUpdatesA = 0;
        var nDragUpdatesB = 0;
        final game = FlameGame(
          children: [
            ScaleDragWithCallbacksComponent(
              position: Vector2(0, 0),
              size: Vector2.all(100),
              onDragUpdate: (e) => nDragUpdatesA++,
            ),
            ScaleDragWithCallbacksComponent(
              position: Vector2(200, 0),
              size: Vector2.all(100),
              onDragUpdate: (e) => nDragUpdatesB++,
            ),
          ],
        );
        await tester.pumpWidget(GameWidget(game: game));
        await tester.pump();
        await tester.pump();

        const intervals = 10;
        await tester.timedZoomFrom(
          const Offset(50, 50),
          const Offset(10, 0),
          const Offset(250, 50),
          const Offset(-10, 0),
          const Duration(milliseconds: 300),
          intervals: intervals,
        );

        expect(nDragUpdatesA, greaterThan(0));
        expect(nDragUpdatesB, greaterThan(0));
      },
    );

    testWidgets(
      'scale event scale factor respects camera & zoom',
      (tester) async {
        final game = makeFixedResolutionGame();
        final scales = [];

        game.camera.viewfinder.zoom = 3;

        game.world.add(
          ScaleDragWithCallbacksComponent(
            position: Vector2.all(-5),
            size: Vector2.all(10),
            onScaleUpdate: (event) {
              scales.add(event.scale);
            },
          ),
        );
        await tester.pumpWidget(GameWidget(game: game));
        await tester.pump();
        await tester.pump();

        final canvasSize = game.canvasSize;

        final center = (canvasSize / 2).toOffset();
        await tester.timedZoomFrom(
          center.translate(-1, 0),
          const Offset(-20, 0),
          center.translate(1, 0),
          const Offset(20, 0),
          const Duration(milliseconds: 300),
          intervals: 10,
        );

        expect(scales, List.generate(20, (i) => i + 2));
      },
    );

    testWidgets(
      'scale event rotation respects camera & zoom',
      (tester) async {
        final game = makeFixedResolutionGame();
        final rotations = [];

        game.camera.viewfinder.zoom = 3;

        game.world.add(
          ScaleDragWithCallbacksComponent(
            position: Vector2.all(-5),
            size: Vector2.all(10),
            onScaleUpdate: (event) {
              rotations.add(event.rotation);
            },
          ),
        );
        await tester.pumpWidget(GameWidget(game: game));
        await tester.pump();
        await tester.pump();

        final canvasSize = game.canvasSize;

        final center = (canvasSize / 2).toOffset();
        await tester.timedZoomFrom(
          center.translate(-1, 0),
          const Offset(0, 20),
          center.translate(1, 0),
          const Offset(0, -20),
          const Duration(milliseconds: 300),
          intervals: 10,
        );

        // computation of angle using trigonometry with triangle having a size
        // of length 1 and one of length i.
        final expected = List.generate(20, (i) => -atan(i + 1));
        for (var i = 0; i < expected.length; i++) {
          expect(rotations[i], closeTo(expected[i], 1e-6));
        }
      },
    );

    testWidgets(
      'drag event delta respects camera & zoom',
      (tester) async {
        // canvas size is 800x600 so this means a 10x logical scale across
        // both dimensions
        final game = makeFixedResolutionGame();

        game.camera.viewfinder.zoom = 2;

        final deltas = <Vector2>[];
        game.world.add(
          ScaleDragWithCallbacksComponent(
            position: Vector2.all(-5),
            size: Vector2.all(10),
            onDragUpdate: (event) => deltas.add(event.localDelta),
          ),
        );
        await tester.pumpWidget(GameWidget(game: game));
        await tester.pump();
        await tester.pump();

        final canvasSize = game.canvasSize;
        await tester.dragFrom(
          (canvasSize / 2).toOffset(),
          Offset(canvasSize.x / 10, 0),
        );
        final totalDelta = deltas.reduce((a, b) => a + b);
        expect(totalDelta, Vector2(4, 0));
      },
    );

    testWidgets(
      'drag event delta respects widget positioning',
      (tester) async {
        // canvas size is 800x600 so this means a 10x logical scale across
        // both dimensions
        final game = makeFixedResolutionGame();

        game.camera.viewfinder.zoom = 1 / 2;

        final deltas = <Vector2>[];
        game.world.add(
          ScaleDragWithCallbacksComponent(
            position: Vector2.all(-5),
            size: Vector2.all(10),
            onDragUpdate: (event) => deltas.add(event.localDelta),
          ),
        );
        await tester.pumpWidget(
          FlameTestApp(
            child: Stack(
              children: [
                Positioned(
                  left: 100.0,
                  top: 200.0,
                  width: 800,
                  height: 600,
                  child: GameWidget(game: game),
                ),
              ],
            ),
          ),
        );
        await tester.pump();
        await tester.pump();

        final canvasSize = game.canvasSize;

        // no offset
        await tester.dragFrom(
          (canvasSize / 2).toOffset(),
          Offset(canvasSize.x / 10, 0),
        );
        expect(deltas, isEmpty);

        // accounting for offset
        await tester.dragFrom(
          (canvasSize / 2 + Vector2(100, 200)).toOffset(),
          Offset(canvasSize.x / 10, 0),
        );
        expect(deltas, isNotEmpty);
        final totalDelta = deltas.reduce((a, b) => a + b);
        expect(totalDelta, Vector2(16, 0));
      },
    );
  });

  group('ScaleAndDragInteractions', () {
    for (final step in [40.0, 20.0, 5.0]) {
      testWidgets(
        'movement before the drag is accepted is reported with steps of $step',
        (tester) async {
          final game = _TapDragScaleGame();
          await tester.pumpWidget(GameWidget(game: game));
          await tester.pump();
          await tester.pump();

          final gesture = await tester.startGesture(const Offset(100, 100));
          for (var x = 0.0; x < 120; x += step) {
            await gesture.moveBy(Offset(step, 0));
          }
          await gesture.up();
          await tester.pump(const Duration(seconds: 1));

          expect(game.totalDelta, Vector2(120, 0));
        },
      );
    }

    testWidgets(
      'movement before the drags are accepted is reported for both pointers',
      (tester) async {
        final game = _TapDragScaleGame();
        await tester.pumpWidget(GameWidget(game: game));
        await tester.pump();
        await tester.pump();

        final gesture1 = await tester.startGesture(const Offset(100, 100));
        final gesture2 = await tester.startGesture(const Offset(200, 100));
        for (var i = 0; i < 12; i++) {
          await gesture1.moveBy(const Offset(0, 5));
          await gesture2.moveBy(const Offset(10, 0));
        }
        await gesture1.up();
        await gesture2.up();
        await tester.pump(const Duration(seconds: 1));

        expect(game.totalDelta, Vector2(120, 60));
      },
    );

    testWidgets(
      'scale event triggers both scale and drag',
      (tester) async {
        final game = makeFixedResolutionGame();

        final component = ScaleDragWithCallbacksComponent(
          position: Vector2.all(-5),
          size: Vector2.all(10),
        );
        game.world.add(component);
        await tester.pumpWidget(GameWidget(game: game));
        await tester.pump();
        await tester.pump();

        final canvasSize = game.canvasSize;

        final center = (canvasSize / 2).toOffset();
        await tester.timedZoomFrom(
          center.translate(-1, 0),
          const Offset(0, 20),
          center.translate(1, 0),
          const Offset(0, -20),
          const Duration(milliseconds: 300),
          intervals: 10,
        );

        await tester.pump();
        await tester.pump();

        expect(component.scaleStartEvent, equals(1));
        expect(component.scaleUpdateEvent, greaterThan(0));
        expect(component.scaleEndEvent, equals(1));
        expect(component.dragStartEvent, equals(2));
        expect(component.dragUpdateEvent, greaterThan(0));
        expect(component.dragEndEvent, equals(2));
      },
    );

    testWidgets(
      '''adding drag component after scale component 
    upgrade dispatcher to multiDragMultiDragScaleDispatcher''',
      (tester) async {
        final game = makeFixedResolutionGame();

        final scaleComponent = ScaleWithCallbacksComponent();
        game.world.add(scaleComponent);
        await tester.pumpWidget(GameWidget(game: game));
        await tester.pump(const Duration(milliseconds: 50));

        final dragComponent = DragWithCallbacksComponent();
        game.world.add(dragComponent);

        await tester.pump();
        await tester.pump();
        expect(game.children.toList()[1], isA<MultiDragScaleDispatcher>());
      },
    );

    testWidgets(
      '''adding scale component after drag
     component allows current dragging to continue''',
      (tester) async {
        final game = makeFixedResolutionGame();
        final dragComponent = DragWithCallbacksComponent(
          position: Vector2.all(-5),
          size: Vector2.all(10),
        );

        game.world.add(dragComponent);
        await tester.pumpWidget(GameWidget(game: game));
        await tester.pump();

        Future<void> injectScale() async {
          final scaleComponent = ScaleWithCallbacksComponent();
          game.world.add(scaleComponent);
          await tester.pump();
          expect(dragComponent.isDragged, true);
        }

        final center = (game.canvasSize / 2).toOffset();

        await tester.dragWithInjection(
          center,
          const Offset(20, 0),
          const Duration(milliseconds: 200),
          injectScale,
        );
      },
    );

    testWidgets(
      '''adding drag component after scale
     component allows current scaling to continue''',
      (tester) async {
        final game = makeFixedResolutionGame();
        final scaleComponent = ScaleWithCallbacksComponent(
          position: Vector2.all(-5),
          size: Vector2.all(10),
        );

        game.world.add(scaleComponent);
        await tester.pumpWidget(GameWidget(game: game));
        await tester.pump();

        Future<void> injectDrag() async {
          final dragComponent = DragWithCallbacksComponent();
          game.world.add(dragComponent);
          await tester.pump();
          expect(scaleComponent.isScaling, true);
        }

        final center = (game.canvasSize / 2).toOffset();

        await tester.zoomFromWithInjection(
          startLocation1: center.translate(-3, 0),
          offset1: const Offset(15, 2),
          startLocation2: center.translate(3, 0),
          offset2: const Offset(-15, -2),
          duration: const Duration(milliseconds: 200),
          onHalfway: injectDrag,
        );
      },
    );

    testWithFlameGame(
      'adding DragCallbacks after ScaleCallbacks reuses the same dispatcher',
      (game) async {
        await game.ensureAdd(ScaleCallbacksComponent());
        expect(game.children.whereType<MultiDragScaleDispatcher>().length, 1);

        await game.ensureAdd(DragCallbacksComponent());
        game.update(0);

        expect(game.children.whereType<MultiDragScaleDispatcher>().length, 1);
      },
    );

    testWithFlameGame(
      'adding ScaleCallbacks after DragCallbacks reuses the same dispatcher',
      (game) async {
        await game.ensureAdd(DragCallbacksComponent());
        expect(game.children.whereType<MultiDragScaleDispatcher>().length, 1);

        await game.ensureAdd(ScaleCallbacksComponent());
        game.update(0);

        expect(game.children.whereType<MultiDragScaleDispatcher>().length, 1);
      },
    );
  });
}

class _TapDragScaleGame()
    extends FlameGame
    with TapCallbacks, DragCallbacks, ScaleCallbacks {
  final totalDelta = Vector2.zero();

  @override
  void onDragUpdate(DragUpdateEvent event) {
    super.onDragUpdate(event);
    totalDelta.add(event.canvasDelta);
  }
}
