import 'dart:ui';

import 'package:canvas_test/canvas_test.dart';
import 'package:flame/camera.dart';
import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/experimental.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Viewfinder', () {
    testWithFlameGame(
      'default camera centers the view in canvas',
      (game) async {
        final world = World()..addToParent(game);
        final camera = CameraComponent(world: world)..addToParent(game);
        world.add(_Rect());
        await game.ready();
        expect(game.canvasSize, closeToVector(Vector2(800, 600)));
        expect(camera.viewfinder.position, closeToVector(Vector2(0, 0)));
        expect(camera.viewfinder.zoom, 1);

        // By default, the camera uses anchor=center, and places the world's
        // point (0,0) there. This means the camera applies default translation
        // of (400,300).
        final canvas = MockCanvas();
        game.render(canvas);
        expect(
          canvas,
          MockCanvas()
            ..translate(400, 300)
            ..drawRect(const Rect.fromLTWH(0, 0, 80, 60))
            ..translate(0, 0),
        );
      },
    );

    testWithFlameGame(
      'camera can be moved by setting position x and y directly',
      (game) async {
        final world = World()..addToParent(game);
        final camera = CameraComponent(world: world)..addToParent(game);
        world.add(_Rect());
        await game.ready();

        camera.viewfinder.position.x = 100;
        camera.viewfinder.position.y = -50;
        expect(camera.viewfinder.position, closeToVector(Vector2(100, -50)));
        expect(
          camera.viewfinder.transform.offset,
          closeToVector(Vector2(-100, 50)),
        );

        final canvas = MockCanvas();
        game.render(canvas);
        expect(
          canvas,
          MockCanvas()
            ..translate(300, 350) // (800,600)/2 - (100,-50)
            ..drawRect(const Rect.fromLTWH(0, 0, 80, 60))
            ..translate(0, 0),
        );
      },
    );

    testWithFlameGame(
      'modifying position in place updates visibleWorldRect',
      (game) async {
        final world = World()..addToParent(game);
        final camera = CameraComponent(world: world)..addToParent(game);
        await game.ready();

        expect(
          camera.visibleWorldRect,
          const Rect.fromLTRB(-400, -300, 400, 300),
        );

        camera.viewfinder.position.add(Vector2(100, 50));
        expect(
          camera.visibleWorldRect,
          const Rect.fromLTRB(-300, -250, 500, 350),
        );

        camera.viewfinder.position.setValues(-10, 20);
        expect(
          camera.visibleWorldRect,
          const Rect.fromLTRB(-410, -280, 390, 320),
        );
      },
    );

    testWithFlameGame(
      'default camera centers on a given world point',
      (game) async {
        final world = World()..addToParent(game);
        final camera = CameraComponent(world: world)
          ..viewfinder.position = Vector2(100, -50)
          ..addToParent(game);
        world.add(_Rect());
        await game.ready();
        expect(camera.viewfinder.position, closeToVector(Vector2(100, -50)));

        final canvas = MockCanvas();
        game.render(canvas);
        expect(
          canvas,
          MockCanvas()
            ..translate(300, 350) // (800,600)/2 - (100,-50)
            ..drawRect(const Rect.fromLTWH(0, 0, 80, 60))
            ..translate(0, 0),
        );
      },
    );

    testWithFlameGame(
      'default camera apply zoom > 1',
      (game) async {
        final world = World()..addToParent(game);
        final camera = CameraComponent(world: world)
          ..viewfinder.zoom = 2
          ..addToParent(game);
        world.add(_Rect()..position = Vector2(20, 10));
        await game.ready();
        expect(camera.viewfinder.zoom, 2);

        final canvas = MockCanvas();
        game.render(canvas);
        expect(
          canvas,
          MockCanvas()
            ..translate(400, 300) // viewfinder translate
            ..scale(2)
            ..translate(20, 10) // rectangle translate
            ..drawRect(const Rect.fromLTWH(0, 0, 80, 60))
            ..translate(0, 0),
        );
      },
    );

    testWithFlameGame(
      'default camera with zoom > 1 and non-zero position',
      (game) async {
        final world = World()..addToParent(game);
        final camera = CameraComponent(world: world)
          ..viewfinder.zoom = 5
          ..viewfinder.position = Vector2(60, 40)
          ..addToParent(game);
        world.add(_Rect()..position = Vector2(20, 10));
        await game.ready();
        expect(camera.viewfinder.zoom, 5);

        final canvas = MockCanvas();
        game.render(canvas);
        expect(
          canvas,
          MockCanvas()
            ..translate(400, 300) // canvas center
            ..scale(5)
            ..translate(-60, -40) // viewfinder translate
            ..translate(20, 10) // rectangle translate
            ..drawRect(const Rect.fromLTWH(0, 0, 80, 60))
            ..translate(0, 0),
        );
      },
    );

    testWithFlameGame(
      'camera move effect',
      (game) async {
        final world = World()..addToParent(game);
        final camera = CameraComponent(world: world)..addToParent(game);
        camera.viewfinder.add(
          MoveEffect.by(Vector2(5, 13), EffectController(duration: 1)),
        );
        camera.viewport.add(
          MoveEffect.by(Vector2(40, -77), EffectController(duration: 1)),
        );
        await game.ready();

        for (var t = 0.0; t < 1.0; t += 0.1) {
          final value1 = Vector2(5 * t, 13 * t);
          expect(
            camera.viewfinder.position,
            closeToVector(value1, toleranceVector2Float32(value1)),
          );
          final value2 = Vector2(40 * t, -77 * t);
          expect(
            camera.viewport.position,
            closeToVector(value2, toleranceVector2Float32(value2)),
          );
          game.update(0.1);
        }
      },
    );

    testWithFlameGame(
      'default camera with non-central anchor and zoom',
      (game) async {
        final world = World()
          ..add(_Rect()..position = Vector2(20, 10))
          ..addToParent(game);
        CameraComponent(world: world)
          ..viewfinder.zoom = 2
          ..viewfinder.anchor = const Anchor(0.1, 0.7)
          ..addToParent(game);
        await game.ready();

        final canvas = MockCanvas();
        game.render(canvas);
        expect(
          canvas,
          MockCanvas()
            ..translate(800 * 0.1, 600 * 0.7) // viewfinder logical center
            ..scale(2) // zoom
            ..translate(20, 10) // rectangle translate
            ..drawRect(const Rect.fromLTWH(0, 0, 80, 60))
            ..translate(0, 0),
        );
      },
    );

    testWithFlameGame(
      'camera zoom effect',
      (game) async {
        final world = World()..addToParent(game);
        final camera = CameraComponent(world: world)..addToParent(game);
        camera.viewfinder.add(
          ScaleEffect.to(Vector2.all(2), EffectController(duration: 1)),
        );
        await game.ready();

        for (var t = 0.0; t < 1.0; t += 0.1) {
          final value = 1 + t;
          expect(
            camera.viewfinder.zoom,
            closeTo(value, toleranceFloat32(value)),
          );
          game.update(0.1);
        }
      },
    );

    testWithFlameGame(
      'camera rotate effect',
      (game) async {
        final world = World()..addToParent(game);
        final camera = CameraComponent(world: world)..addToParent(game);
        camera.viewfinder.add(
          RotateEffect.by(1, EffectController(duration: 1)),
        );
        await game.ready();

        for (var t = 0.0; t < 1.0; t += 0.1) {
          expect(camera.viewfinder.angle, closeTo(t, 1e-15));
          game.update(0.1);
        }
      },
    );

    testWithFlameGame('can change visibleGameSize directly', (game) async {
      final world = World()..addToParent(game);
      final cameraComponent = CameraComponent(world: world)..addToParent(game);
      expect(
        () => cameraComponent.viewfinder.visibleGameSize = Vector2(100, 100),
        returnsNormally,
      );
    });

    testWithFlameGame(
      'can change visibleGameSize directly with FixedAspectRatioViewport',
      (game) async {
        final world = World()..addToParent(game);
        final cameraComponent = CameraComponent(
          world: world,
          viewport: FixedAspectRatioViewport(aspectRatio: 0.2),
        )..addToParent(game);
        expect(
          () => cameraComponent.viewfinder.visibleGameSize = Vector2(100, 100),
          returnsNormally,
        );
      },
    );

    testWithFlameGame(
      'visibleGameSize is fitted within the resolution of a '
      'FixedResolutionViewport',
      (game) async {
        game.onGameResize(Vector2(1600, 1200));
        final world = World()..addToParent(game);
        final camera = CameraComponent.withFixedResolution(
          width: 800,
          height: 600,
          world: world,
        )..addToParent(game);
        await game.ready();

        camera.viewfinder.visibleGameSize = Vector2(400, 200);
        expect(camera.viewfinder.zoom, 2);
        expect(camera.visibleWorldRect.size, const Size(400, 300));

        game.onGameResize(Vector2(400, 300));
        expect(camera.viewfinder.zoom, 2);
        expect(camera.visibleWorldRect.size, const Size(400, 300));
      },
    );

    testWithFlameGame(
      'visibleGameSize is kept when the viewport is resized',
      (game) async {
        final world = World()..addToParent(game);
        final camera = CameraComponent(
          world: world,
          viewport: FixedSizeViewport(200, 200),
        )..addToParent(game);
        await game.ready();

        camera.viewfinder.visibleGameSize = Vector2(100, 100);
        expect(camera.viewfinder.zoom, 2);

        camera.viewport.size = Vector2(400, 300);
        expect(camera.viewfinder.zoom, 3);
      },
    );

    testWithFlameGame(
      'visibleGameSize is kept when the game is resized after replacing the '
      'viewport',
      (game) async {
        final world = World()..addToParent(game);
        final camera = CameraComponent(world: world)..addToParent(game);
        await game.ready();
        camera.viewport = MaxViewport();
        await game.ready();
        camera.viewfinder.visibleGameSize = Vector2(100, 100);

        game.onGameResize(Vector2(1000, 500));
        expect(camera.viewfinder.zoom, 5);
      },
    );

    testWithFlameGame(
      'visibleGameSize can be set before the viewport has a size',
      (game) async {
        final world = World()..addToParent(game);
        final camera = CameraComponent(world: world);
        camera.viewfinder.visibleGameSize = Vector2(100, 100);
        expect(camera.viewfinder.zoom, 1);

        camera.addToParent(game);
        await game.ready();
        expect(camera.viewfinder.zoom, 6);
      },
    );

    testWithFlameGame(
      'visibleGameSize keeps the camera in place within viewport-aware bounds '
      'when the game is resized',
      (game) async {
        game.onGameResize(Vector2(400, 300));
        final camera = game.camera;
        camera.viewfinder.visibleGameSize = Vector2(400, 300);
        camera.setBounds(
          Rectangle.fromLTRB(0, 0, 1000, 1000),
          considerViewport: true,
        );
        await game.ready();
        camera.viewfinder.position = Vector2(200, 150);
        game.update(0);

        game.onGameResize(Vector2(800, 600));
        game.update(0);
        expect(camera.viewfinder.zoom, 2);
        expect(camera.viewfinder.position, Vector2(200, 150));
      },
    );

    testWithFlameGame(
      'visibleGameSize keeps the camera in place within viewport-aware bounds '
      'when the viewport is replaced',
      (game) async {
        final world = World()..addToParent(game);
        final camera = CameraComponent(
          world: world,
          viewport: FixedSizeViewport(400, 300),
        )..addToParent(game);
        await game.ready();
        camera.viewfinder.visibleGameSize = Vector2(400, 300);
        camera.setBounds(
          Rectangle.fromLTRB(0, 0, 1000, 1000),
          considerViewport: true,
        );
        await game.ready();
        camera.viewfinder.position = Vector2(200, 150);
        game.update(0);

        camera.viewport = FixedSizeViewport(800, 600);
        await game.ready();
        game.update(0);
        expect(camera.viewfinder.zoom, 2);
        expect(camera.viewfinder.position, Vector2(200, 150));
      },
    );

    test('scale is in the units of an overridden zoom', () {
      final viewfinder = _ScaledZoomViewfinder()..zoom = 2;
      expect(viewfinder.transform.scale, Vector2.all(20));
      expect(viewfinder.scale, Vector2.all(2));

      // This is what a ScaleEffect does.
      viewfinder.scale += Vector2.all(1);
      expect(viewfinder.zoom, 3);
      expect(viewfinder.transform.scale, Vector2.all(30));
    });
  });
}

/// A viewfinder that renders each unit of zoom as ten pixels.
class _ScaledZoomViewfinder() extends Viewfinder {
  @override
  double get zoom => super.zoom / 10;

  @override
  set zoom(double value) => super.zoom = value * 10;
}

/// Simple rectangle with default size 80x60.
class _Rect() extends PositionComponent {
  this : super(size: Vector2(80, 60));

  @override
  void render(Canvas canvas) {
    canvas.drawRect(size.toRect(), Paint());
  }
}
