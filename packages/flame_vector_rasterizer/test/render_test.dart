// Checks HasVectorRasterizer's renderer and frames, in flutter_tester, with
// vector_rasterizer's canvas renderer. From this package's folder:
//   flutter test test/render_test.dart
//
// When a component throws while the game draws its tree, the run that ended
// before it must still draw, and the frame must render. A renderer created
// after the game is removed must be disposed of. A renderer that fails to be
// created must fall back to the canvas renderer, and report the error.
// Settings the renderer can't take must throw on every frame. The frame must
// be at the device pixel ratio of the game's view, or lower, to fit the
// renderer's largest viewport. And a game can pick the atlas renderer, which
// draws under `--enable-impeller --enable-flutter-gpu`.

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame_vector_rasterizer/flame_vector_rasterizer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _size = 40;

// A red square filling its 10 × 10 SVG.
final _square = Uint8List.fromList(
  utf8.encode(
    '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"> '
    '<rect width="10" height="10" fill="#ff0000"/></svg>',
  ),
);

class _Game() extends FlameGame with HasVectorRasterizer;

class _BadSlots() extends FlameGame with HasVectorRasterizer {
  @override
  int get rasterizerSlots => 1;
}

class _BadSamples() extends FlameGame with HasVectorRasterizer {
  @override
  int get rasterizerMeshSamples => 2;
}

class _CanvasGpu() extends FlameGame with HasVectorRasterizer {
  @override
  VectorRasterizerBackend get rasterizerGpu => VectorRasterizerBackend.canvas;
}

// A game whose GPU renderer fails to be created, as on a driver error.
class _Failing() extends FlameGame with HasVectorRasterizer {
  @override
  Future<VectorRasterizerRenderer> debugCreateRenderer() async =>
      throw StateError('no pipelines');
}

class _Throwing() extends Component {
  @override
  void render(Canvas canvas) => throw StateError('render failed');
}

// The game's renderer, with a largest viewport of 16 pixels per side, as the
// GPU renderers have one (4096 or more).
class _SmallViewport(final VectorRasterizerRenderer _renderer)
    implements VectorRasterizerRenderer {
  @override
  int? get maxViewportSize => 16;

  @override
  VectorRasterizerBackend get backend => _renderer.backend;

  @override
  int get slots => _renderer.slots;

  @override
  int get atlasResizes => _renderer.atlasResizes;

  @override
  int get atlasBytes => _renderer.atlasBytes;

  @override
  void trimAtlas() => _renderer.trimAtlas();

  @override
  VectorRasterizerFrame beginFrame(
    int width,
    int height, {
    bool curves = true,
  }) => _renderer.beginFrame(width, height, curves: curves);

  @override
  void dispose() => _renderer.dispose();
}

class _SmallGame() extends FlameGame with HasVectorRasterizer {
  @override
  Future<VectorRasterizerRenderer> debugCreateRenderer() async =>
      _SmallViewport(await super.debugCreateRenderer());
}

// A game that picks the atlas renderer.
class _AtlasGame() extends FlameGame with HasVectorRasterizer {
  @override
  VectorRasterizerBackend get rasterizerGpu => VectorRasterizerBackend.gpu;
}

/// Returns [game]'s frame, [width] × [height], as RGBA.
Future<Uint8List> _render(FlameGame game, int width, int height) async {
  final recorder = PictureRecorder();
  game.render(Canvas(recorder));
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData();
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  test('a component that throws leaves the run before it drawn', () async {
    final svg = RasterizerSvg.fromBytes(_square);
    final game = _Game()..onGameResize(Vector2.all(_size.toDouble()));
    await game.start();
    game.world.addAll([
      RasterizerSvgComponent(
        svg: svg,
        size: Vector2.all(10),
        anchor: Anchor.center,
      ),
      _Throwing()..priority = 1,
    ]);
    await game.ready();
    await game.rasterizerReady;
    final recorder = PictureRecorder();
    expect(() => game.render(Canvas(recorder)), throwsStateError);
    final image = await recorder.endRecording().toImage(_size, _size);
    final pixels = (await image.toByteData())!.buffer.asUint8List();
    image.dispose();
    const i = 4 * (20 * _size + 20);
    expect(pixels.sublist(i, i + 4), [255, 0, 0, 255]);
    expect(game.rasterizerFrame?.entryCount, 1);
    game.onRemove();
    svg.dispose();
  });

  test('a game nested in another draws its vectors in its own frame', () async {
    final svg = RasterizerSvg.fromBytes(_square);
    final outer = FlameGame()..onGameResize(Vector2.all(_size.toDouble()));
    await outer.start();
    final game = _Game();
    outer.add(game);
    await outer.ready();
    game.world.add(
      RasterizerSvgComponent(
        svg: svg,
        size: Vector2.all(10),
        anchor: Anchor.center,
      ),
    );
    // A nested game processes its own lifecycle events.
    await game.ready();
    await game.rasterizerReady;
    final pixels = await _render(outer, _size, _size);
    expect(game.rasterizerFrame?.entryCount, 1);
    const i = 4 * (20 * _size + 20);
    expect(pixels.sublist(i, i + 4), [255, 0, 0, 255]);
    outer.onRemove();
    svg.dispose();
  });

  test('a renderer created after the game is removed is disposed of', () async {
    final game = _Game()..onGameResize(Vector2.all(_size.toDouble()));
    final ready = game.rasterizerReady;
    game.onRemove();
    final renderer = await ready;
    expect(game.rasterizer, isNull);
    expect(() => renderer.beginFrame(_size, _size), throwsStateError);
    // Read while the game is removed, rasterizerReady gives another
    // renderer, also disposed of.
    final removed = await game.rasterizerReady;
    expect(removed, isNot(same(renderer)));
    expect(game.rasterizer, isNull);
    expect(() => removed.beginFrame(_size, _size), throwsStateError);
    // Mounted and drawn again, the game creates a new renderer. Removed
    // again, it forgets its last frame.
    // ignore: invalid_use_of_internal_member
    game.mount();
    game.render(Canvas(PictureRecorder()));
    expect(await game.rasterizerReady, isNot(same(renderer)));
    game.render(Canvas(PictureRecorder()));
    expect(game.rasterizerFrame, isNotNull);
    game.onRemove();
    expect(game.rasterizerFrame, isNull);
  });

  test(
    'removing a game with HasVectorRasterizer disposes of the renderers of the '
    'games with HasVectorRasterizer nested in it',
    () async {
      final outer = _Game()..onGameResize(Vector2.all(_size.toDouble()));
      await outer.start();
      final drawn = _Game();
      final pending = _Game();
      outer.addAll([drawn, pending]);
      await outer.ready();
      await drawn.rasterizerReady;
      outer.render(Canvas(PictureRecorder()));
      final renderer = drawn.rasterizer!;
      expect(drawn.rasterizerFrame, isNotNull);
      // Created while the outer game is removed.
      final ready = pending.rasterizerReady;
      outer.onRemove();
      expect(drawn.rasterizer, isNull);
      expect(drawn.rasterizerFrame, isNull);
      expect(() => renderer.beginFrame(_size, _size), throwsStateError);
      final created = await ready;
      expect(pending.rasterizer, isNull);
      expect(() => created.beginFrame(_size, _size), throwsStateError);
      // Drawn again, as when its GameWidget is attached again, a nested game
      // creates a new renderer.
      outer.render(Canvas(PictureRecorder()));
      expect(await drawn.rasterizerReady, isNot(same(renderer)));
      outer.render(Canvas(PictureRecorder()));
      expect(drawn.rasterizerFrame, isNotNull);
      outer.onRemove();
    },
  );

  test('a renderer that fails to be created falls back to canvas, and '
      'reports the error', () async {
    final errors = <FlutterErrorDetails>[];
    final onError = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = onError);
    final game = _Failing()..onGameResize(Vector2.all(_size.toDouble()));
    final renderer = await game.rasterizerReady;
    expect(errors, hasLength(1));
    expect(errors.single.exception, isStateError);
    expect(errors.single.stack, isNotNull);
    expect(errors.single.silent, isTrue);
    expect(renderer.backend, VectorRasterizerBackend.canvas);
    expect(game.rasterizer, same(renderer));
    game.render(Canvas(PictureRecorder()));
    expect(game.rasterizerFrame, isNotNull);
    game.onRemove();
  });

  test("settings the renderer can't take throw each frame", () {
    for (final game in [_BadSlots(), _BadSamples(), _CanvasGpu()]) {
      game.onGameResize(Vector2.all(_size.toDouble()));
      expect(() => game.rasterizerReady, throwsArgumentError);
      for (var i = 0; i < 2; i++) {
        expect(
          () => game.render(Canvas(PictureRecorder())),
          throwsArgumentError,
        );
      }
      expect(game.rasterizer, isNull);
    }
  });

  testWidgets("its frame is at its widget's device pixel ratio", (
    tester,
  ) async {
    final game = _Game();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 2.5),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox.square(
              dimension: _size.toDouble(),
              child: GameWidget(game: game),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 10 && game.rasterizerFrame == null; i++) {
      await tester.runAsync(() => game.rasterizerReady);
      await tester.pump();
    }
    expect(game.rasterizerFrame?.width, (_size * 2.5).ceil());
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a paused game draws again once its renderer is ready', (
    tester,
  ) async {
    final game = _Game()..pauseEngine();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: GameWidget(game: game),
      ),
    );
    for (var i = 0; i < 10 && !game.isAttached; i++) {
      await tester.pump();
    }
    // Its first paint, before the renderer was ready, started creating it.
    await tester.runAsync(() => game.rasterizerReady);
    await tester.pump();
    expect(game.rasterizerFrame, isNotNull);
    await tester.pumpWidget(const SizedBox());
  });

  test("a game larger than the renderer's largest viewport draws its frame "
      'at a lower resolution that fits', () async {
    final svg = RasterizerSvg.fromBytes(_square);
    addTearDown(svg.dispose);
    // Square, and twice as wide as it's high.
    for (final (width, height) in [(_size, _size), (_size, _size ~/ 2)]) {
      final game = _SmallGame()
        ..onGameResize(Vector2(width.toDouble(), height.toDouble()));
      await game.start();
      game.world.add(
        RasterizerSvgComponent(
          svg: svg,
          size: Vector2.all(10),
          anchor: Anchor.center,
        ),
      );
      await game.ready();
      await game.rasterizerReady;
      final pixels = await _render(game, width, height);
      final frame = game.rasterizerFrame!;
      expect((frame.width, frame.height), (16, 16 * height ~/ width));
      // Still drawn at its place in the game, scaled up.
      final i = 4 * (height ~/ 2 * width + width ~/ 2);
      expect(pixels.sublist(i, i + 4), [255, 0, 0, 255]);
      final corner = 4 * (2 * width + 2);
      expect(pixels.sublist(corner, corner + 4), [0, 0, 0, 0]);
      game.onRemove();
    }
  });

  test('a game can pick the atlas renderer, and draw SVGs loaded for it into '
      'its runs', () async {
    final svg = RasterizerSvg.fromBytes(
      _square,
      gpu: VectorRasterizerBackend.gpu,
    );
    addTearDown(svg.dispose);
    final game = _AtlasGame()..onGameResize(Vector2.all(_size.toDouble()));
    addTearDown(game.onRemove);
    await game.start();
    game.world.add(
      RasterizerSvgComponent(
        svg: svg,
        size: Vector2.all(10),
        anchor: Anchor.center,
      ),
    );
    await game.ready();
    final renderer = await game.rasterizerReady;
    // The atlas renderer where it's supported, as under
    // `--enable-impeller --enable-flutter-gpu`, else the canvas renderer.
    final backend = VectorRasterizer.of(VectorRasterizerBackend.gpu).backend;
    expect(renderer.backend, backend);
    expect(svg.scene.backend, backend);
    final pixels = await _render(game, _size, _size);
    const i = 4 * (20 * _size + 20);
    expect(pixels.sublist(i, i + 4), [255, 0, 0, 255]);
    expect(game.rasterizerFrame!.entryCount, 1);
    expect(game.rasterizerFrame!.runs, hasLength(1));
  });
}
