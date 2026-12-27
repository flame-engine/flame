import 'dart:ui';

import 'package:flame/camera.dart';
import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CameraComponent.pixelSnapping', () {
    FlameGame gameWith(CameraComponent camera) {
      return FlameGame(camera: camera, world: camera.world);
    }

    group('FixedResolutionViewport', () {
      testWithGame(
        'scales the resolution by whole physical pixels',
        () => gameWith(
          CameraComponent.withFixedResolution(
            width: 320,
            height: 180,
            world: World(),
            pixelSnapping: true,
            pixelRatio: 2.625,
          ),
        ),
        (game) async {
          game.onGameResize(Vector2(1000, 500));
          final viewport = game.camera.viewport as FixedResolutionViewport;

          // Unsnapped the scale would be 500 / 180 = 2.78 logical pixels,
          // which is 7.29 physical pixels.
          expect(viewport.scale.x * 2.625, closeTo(7, 1e-4));
          expect(viewport.scale.y, viewport.scale.x);
          expect(viewport.size.x * 2.625, closeTo(320 * 7, 1e-4));
          expect(viewport.size.y * 2.625, closeTo(180 * 7, 1e-4));
          expect(viewport.virtualSize, Vector2(320, 180));

          final topLeft = viewport.localToGlobal(Vector2.zero());
          expect(topLeft.x * 2.625, closeTo((topLeft.x * 2.625).round(), 1e-4));
          expect(topLeft.y * 2.625, closeTo((topLeft.y * 2.625).round(), 1e-4));
          // It stays centered to within a physical pixel.
          expect(topLeft.x, closeTo((1000 - viewport.size.x) / 2, 1 / 2.625));
          expect(topLeft.y, closeTo((500 - viewport.size.y) / 2, 1 / 2.625));
        },
      );

      testWithGame(
        'keeps a scale that is already a whole number of pixels',
        () => gameWith(
          CameraComponent.withFixedResolution(
            width: 320,
            height: 180,
            world: World(),
            pixelSnapping: true,
            pixelRatio: 3,
          ),
        ),
        (game) async {
          game.onGameResize(Vector2(640, 360));
          final viewport = game.camera.viewport as FixedResolutionViewport;
          expect(viewport.scale.x, closeTo(2, 1e-4));
          expect(viewport.size, closeToVector(Vector2(640, 360), 1e-4));
          expect(viewport.position, closeToVector(Vector2.zero(), 1e-4));
        },
      );

      testWithGame(
        'does not snap when the canvas is smaller than the resolution',
        () => gameWith(
          CameraComponent.withFixedResolution(
            width: 800,
            height: 600,
            world: World(),
            pixelSnapping: true,
            pixelRatio: 1,
          ),
        ),
        (game) async {
          game.onGameResize(Vector2(400, 300));
          final viewport = game.camera.viewport as FixedResolutionViewport;
          expect(viewport.scale.x, 0.5);
          expect(viewport.size, Vector2(400, 300));
        },
      );

      testWithGame(
        'is laid out again when pixel snapping is toggled',
        () => gameWith(
          CameraComponent.withFixedResolution(
            width: 320,
            height: 180,
            world: World(),
            pixelRatio: 1,
          ),
        ),
        (game) async {
          game.onGameResize(Vector2(1000, 500));
          final viewport = game.camera.viewport as FixedResolutionViewport;
          expect(viewport.scale.x, closeTo(500 / 180, 1e-4));

          game.camera.pixelSnapping = true;
          expect(viewport.scale.x, 2);
          expect(viewport.size, Vector2(640, 360));
          expect(
            game.camera.visibleWorldRect,
            const Rect.fromLTRB(-160, -90, 160, 90),
          );

          game.camera.pixelRatio = 2;
          game.update(0);
          expect(viewport.scale.x, 2.5);

          game.camera.pixelSnapping = false;
          expect(viewport.scale.x, closeTo(500 / 180, 1e-4));
        },
      );
    });

    group('Viewfinder', () {
      testWithGame(
        'renders with the closest zoom of whole physical pixels',
        () => gameWith(
          CameraComponent(
            world: World(),
            pixelSnapping: true,
            pixelRatio: 2.625,
          ),
        ),
        (game) async {
          final viewfinder = game.camera.viewfinder;
          // A unit of the world would cover 2.625 physical pixels.
          expect(viewfinder.zoom, 1);
          expect(viewfinder.transform.scale.x * 2.625, closeTo(3, 1e-4));

          viewfinder.zoom = 2.2;
          expect(viewfinder.zoom, 2.2);
          expect(viewfinder.transform.scale.x * 2.625, closeTo(6, 1e-4));
          expect(viewfinder.transform.scale.y, viewfinder.transform.scale.x);

          // Less than a physical pixel per unit can't be snapped.
          viewfinder.zoom = 0.1;
          expect(viewfinder.transform.scale.x, closeTo(0.1, 1e-4));
        },
      );

      testWithGame(
        'takes the scale of the viewport into account',
        () => gameWith(
          CameraComponent.withFixedResolution(
            width: 320,
            height: 180,
            world: World(),
            pixelSnapping: true,
            pixelRatio: 1,
          ),
        ),
        (game) async {
          game.onGameResize(Vector2(960, 540));
          final viewfinder = game.camera.viewfinder;
          viewfinder.zoom = 1.4;
          // The viewport has a scale of 3, so the zoom snaps to thirds.
          expect(viewfinder.transform.scale.x, closeTo(4 / 3, 1e-4));
        },
      );

      testWithGame(
        'only snaps a zoom from visibleGameSize downwards',
        () => gameWith(
          CameraComponent(world: World(), pixelSnapping: true, pixelRatio: 1),
        ),
        (game) async {
          game.onGameResize(Vector2(1000, 500));
          final viewfinder = game.camera.viewfinder;
          viewfinder.visibleGameSize = Vector2(0, 180);
          expect(viewfinder.zoom, closeTo(500 / 180, 1e-4));
          expect(viewfinder.transform.scale.x, 2);
          expect(game.camera.visibleWorldRect.height, 250);
        },
      );

      testWithGame(
        'can be zoomed gradually with an effect',
        () => gameWith(
          CameraComponent(world: World(), pixelSnapping: true, pixelRatio: 1),
        ),
        (game) async {
          final viewfinder = game.camera.viewfinder;
          viewfinder.add(
            ScaleEffect.to(Vector2.all(3), EffectController(duration: 1)),
          );
          await game.ready();
          for (var i = 0; i < 100; i++) {
            game.update(0.01);
          }
          expect(viewfinder.zoom, closeTo(3, 1e-4));
          expect(viewfinder.transform.scale.x, 3);
        },
      );

      testWithGame(
        'does not change the zoom when pixel snapping is disabled',
        () => gameWith(CameraComponent(world: World(), pixelRatio: 2.625)),
        (game) async {
          final viewfinder = game.camera.viewfinder;
          viewfinder.zoom = 2.2;
          expect(viewfinder.transform.scale.x, closeTo(2.2, 1e-4));
        },
      );
    });

    group('rendering', () {
      Vector2 renderedOrigin(FlameGame game, _TransformRecorder recorder) {
        final canvas = Canvas(PictureRecorder());
        game.render(canvas);
        return recorder.origin!;
      }

      testWithGame(
        'renders the origin of the world on a physical pixel',
        () => gameWith(
          CameraComponent(
            world: World(),
            pixelSnapping: true,
            pixelRatio: 2.625,
          ),
        ),
        (game) async {
          game.onGameResize(Vector2(801, 601));
          final recorder = _TransformRecorder();
          await game.world.ensureAdd(recorder);

          for (final position in [
            Vector2.zero(),
            Vector2(10.3, -7.77),
            Vector2(1234.5678, 0.01),
          ]) {
            game.camera.viewfinder.position = position;
            final origin = renderedOrigin(game, recorder) * 2.625;
            expect(origin.x, closeTo(origin.x.round(), 1e-3));
            expect(origin.y, closeTo(origin.y.round(), 1e-3));

            // The world is moved by less than a physical pixel.
            final unsnapped = game.camera.localToGlobal(Vector2.zero()) * 2.625;
            expect(origin.x, closeTo(unsnapped.x, 0.5 + 1e-3));
            expect(origin.y, closeTo(unsnapped.y, 0.5 + 1e-3));
          }
        },
      );

      testWithGame(
        'renders the world on the pixel grid in a fixed resolution',
        () => gameWith(
          CameraComponent.withFixedResolution(
            width: 320,
            height: 180,
            world: World(),
            pixelSnapping: true,
            pixelRatio: 2.625,
          ),
        ),
        (game) async {
          game.onGameResize(Vector2(1001, 503));
          final recorder = _TransformRecorder();
          await game.world.ensureAdd(recorder);
          game.camera.viewfinder.position = Vector2(33.333, 12.5);

          final origin = renderedOrigin(game, recorder) * 2.625;
          expect(origin.x, closeTo(origin.x.round(), 1e-3));
          expect(origin.y, closeTo(origin.y.round(), 1e-3));
          final scale = recorder.scale! * 2.625;
          expect(scale, closeTo(scale.round(), 1e-3));
        },
      );

      testWithGame(
        'does not move the world while the viewfinder is rotated',
        () => gameWith(
          CameraComponent(
            world: World(),
            pixelSnapping: true,
            pixelRatio: 2.625,
          ),
        ),
        (game) async {
          game.onGameResize(Vector2(801, 601));
          final recorder = _TransformRecorder();
          await game.world.ensureAdd(recorder);
          game.camera.viewfinder
            ..position = Vector2(10.3, -7.77)
            ..angle = 0.3;

          expect(
            renderedOrigin(game, recorder),
            closeToVector(game.camera.localToGlobal(Vector2.zero()), 1e-3),
          );
        },
      );

      for (final fixedResolution in [true, false]) {
        final viewportName = fixedResolution
            ? 'FixedResolutionViewport'
            : 'MaxViewport';

        test('leaves no seams between tiles with a $viewportName', () async {
          expect(
            await _countSeamPixels(
              pixelSnapping: false,
              fixedResolution: fixedResolution,
            ),
            greaterThan(0),
          );
          expect(
            await _countSeamPixels(
              pixelSnapping: true,
              fixedResolution: fixedResolution,
            ),
            0,
          );
        });
      }

      testWithGame(
        'does not move the world when pixel snapping is disabled',
        () => gameWith(CameraComponent(world: World(), pixelRatio: 2.625)),
        (game) async {
          game.onGameResize(Vector2(801, 601));
          final recorder = _TransformRecorder();
          await game.world.ensureAdd(recorder);
          game.camera.viewfinder.position = Vector2(10.3, -7.77);

          expect(
            renderedOrigin(game, recorder),
            closeToVector(Vector2(400.5 - 10.3, 300.5 + 7.77), 1e-4),
          );
        },
      );
    });
  });
}

class _TransformRecorder() extends Component {
  Vector2? origin;
  double? scale;

  @override
  void render(Canvas canvas) {
    final transform = canvas.getTransform();
    origin = Vector2(transform[12], transform[13]);
    scale = transform[0];
  }
}

/// Renders a world that is covered with white tiles on top of a red background
/// and returns how many of the pixels within the viewport that aren't white,
/// which are the pixels where the background is visible between the tiles.
Future<int> _countSeamPixels({
  required bool pixelSnapping,
  required bool fixedResolution,
}) async {
  const pixelRatio = 2.625;
  const tileSize = 16.0;
  final canvasSize = Vector2(1051 / pixelRatio, 527 / pixelRatio);
  final world = World();
  final camera = fixedResolution
      ? CameraComponent.withFixedResolution(
          width: 160,
          height: 90,
          world: world,
          pixelSnapping: pixelSnapping,
          pixelRatio: pixelRatio,
        )
      : CameraComponent(
          world: world,
          pixelSnapping: pixelSnapping,
          pixelRatio: pixelRatio,
        );
  final game = FlameGame(world: world, camera: camera)
    ..onGameResize(canvasSize)
    ..onLoad()
    ..mount();
  final paint = Paint()..color = const Color(0xFFFFFFFF);
  for (var x = -20; x < 20; x++) {
    for (var y = -20; y < 20; y++) {
      world.add(
        RectangleComponent(
          position: Vector2(x * tileSize, y * tileSize),
          size: Vector2.all(tileSize),
          paint: paint,
        ),
      );
    }
  }
  camera.viewfinder
    ..zoom = fixedResolution ? 1 : 1.37
    ..position = Vector2(33.333, 12.57);
  await game.ready();
  game.update(0);

  final width = (canvasSize.x * pixelRatio).round();
  final height = (canvasSize.y * pixelRatio).round();
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawPaint(Paint()..color = const Color(0xFFFF0000))
    ..scale(pixelRatio);
  game.render(canvas);
  final image = await recorder.endRecording().toImage(width, height);
  final pixels = (await image.toByteData())!;
  image.dispose();

  // The edges of the viewport are left out, since the background is supposed
  // to be visible outside of it.
  final viewport = camera.viewport;
  final topLeft = viewport.localToGlobal(Vector2.zero()) * pixelRatio;
  final bottomRight = topLeft + viewport.size * pixelRatio;
  var seamPixels = 0;
  for (var y = topLeft.y.ceil() + 2; y < bottomRight.y.floor() - 2; y++) {
    for (var x = topLeft.x.ceil() + 2; x < bottomRight.x.floor() - 2; x++) {
      final index = (y * width + x) * 4;
      if (pixels.getUint8(index + 1) != 255 ||
          pixels.getUint8(index + 2) != 255) {
        seamPixels++;
      }
    }
  }
  return seamPixels;
}
