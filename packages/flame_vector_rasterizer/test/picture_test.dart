// Checks RasterizerSvg drawn into a canvas that isn't a game's
// VectorRasterizerCanvas, in flutter_tester. From this package's folder:
//   flutter test test/picture_test.dart
//
// Such a canvas records a picture of its own, as a snapshot or a camera post
// process does. There the SVG draws its paths with dart:ui. Its paint's alpha
// fades each path, and the paint's other fields apply in a layer. An SVG
// imported for a GPU renderer is imported again for the canvas renderer the
// first time it draws there. On the game's own canvas, the SVG still draws
// nothing until the game's renderer is ready. A game whose renderer is the
// canvas renderer, as after a GPU renderer timed out, draws such an SVG the
// same way. An SVG that dart:ui can't parse, though a GPU renderer's import of
// it worked, draws nothing there and warns once. An SVG with an empty rect
// adds nothing to a frame.

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame_vector_rasterizer/flame_vector_rasterizer.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';

import 'canvas_renderer.dart';

const _size = 40;

Uint8List _bytes(String svg) => Uint8List.fromList(utf8.encode(svg));

// A red square filling its 10 × 10 viewBox, which starts at 5, 5.
final _square = _bytes(
  '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10" '
  'viewBox="5 5 10 10"><rect x="5" y="5" width="10" height="10" '
  'fill="#ff0000"/></svg>',
);

// Two red squares, the second over the left half of the first.
final _overlapping = _bytes(
  '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"> '
  '<rect width="10" height="10" fill="#ff0000"/> '
  '<rect width="5" height="10" fill="#ff0000"/></svg>',
);

// A red square, with a byte in a comment that isn't UTF-8. The GPU renderers'
// parser skips the comment, but dart:ui's parser can't decode the SVG.
final _undecodable = Uint8List.fromList([
  ..._bytes(
    '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><!-- ',
  ),
  0xff,
  ..._bytes(' --><rect width="10" height="10" fill="#ff0000"/></svg>'),
]);

// An SVG with no paths and no size, so an empty rect.
final _empty = _bytes(
  '<svg xmlns="http://www.w3.org/2000/svg" width="0" height="0"/>',
);

/// Returns a game with [HasVectorRasterizer] whose renderer is ready, with
/// [svg] drawn 10 × 10 at its top left.
Future<_Game> _gameWith(RasterizerSvg svg) async {
  final game = _Game()..onGameResize(Vector2.all(_size.toDouble()));
  // Removing a game twice is harmless, so tests can still remove theirs.
  addTearDown(game.onRemove);
  game.add(RasterizerSvgComponent(svg: svg, size: Vector2.all(10)));
  await game.start();
  await game.rasterizerReady;
  return game;
}

/// Returns what [draw] draws into a picture, as RGBA.
Future<Uint8List> _picture(void Function(Canvas) draw) async {
  final recorder = PictureRecorder();
  draw(Canvas(recorder));
  final image = await recorder.endRecording().toImage(_size, _size);
  final data = await image.toByteData();
  image.dispose();
  return data!.buffer.asUint8List();
}

List<int> _pixel(Uint8List pixels, int x, int y) {
  final i = 4 * (y * _size + x);
  return pixels.sublist(i, i + 4);
}

const _red = [255, 0, 0, 255];
const _clear = [0, 0, 0, 0];

class _Game() extends FlameGame with HasVectorRasterizer;

class _Snapshot({super.children}) extends PositionComponent with Snapshot;

void main() {
  for (final backend in VectorRasterizerBackend.values) {
    test('a ${backend.name} SVG draws its paths into a picture', () async {
      final svg = RasterizerSvg.debugFromBytes(_square, backend);
      expect(svg.scene.backend, backend);
      final pixels = await _picture((canvas) {
        canvas
          ..translate(10, 10)
          ..scale(2);
        svg.render(canvas, Vector2.all(10));
      });
      expect(_pixel(pixels, 11, 11), _red);
      expect(_pixel(pixels, 29, 29), _red);
      expect(_pixel(pixels, 9, 9), _clear);
      expect(_pixel(pixels, 31, 31), _clear);
      svg.dispose();
    }, skip: skipImportOnWeb(backend));
  }

  test("its paint's alpha fades each path, and its other fields apply as a "
      'layer', () async {
    final svg = RasterizerSvg.fromBytes(_overlapping);
    final faded = Paint()..color = const Color(0x80ffffff);
    final tinted = Paint()
      ..colorFilter = const ColorFilter.mode(
        Color(0xff00ff00),
        BlendMode.srcATop,
      );
    final pixels = await _picture((canvas) {
      svg.render(canvas, Vector2.all(10), overridePaint: faded);
      svg.render(
        canvas..translate(20, 0),
        Vector2.all(10),
        overridePaint: tinted,
      );
      svg.render(
        canvas..translate(0, 20),
        Vector2.all(10),
        overridePaint: Paint()..color = const Color(0x00ffffff),
      );
    });
    // One path at half alpha, then two paths at half alpha each, one over
    // the other.
    expect(_pixel(pixels, 8, 5)[3], closeTo(128, 2));
    expect(_pixel(pixels, 2, 5)[3], closeTo(191, 2));
    expect(_pixel(pixels, 25, 5), [0, 255, 0, 255]);
    expect(_pixel(pixels, 25, 25), _clear);
    svg.dispose();
  });

  test('a srcIn paint changes only the pixels where its paths paint', () async {
    final svg = RasterizerSvg.fromBytes(_square);
    final pixels = await _picture((canvas) {
      canvas
        ..drawPaint(Paint()..color = const Color(0xff00ff00))
        ..translate(10, 10)
        ..scale(2);
      svg.render(
        canvas,
        Vector2.all(10),
        overridePaint: Paint()..blendMode = BlendMode.srcIn,
      );
    });
    expect(_pixel(pixels, 20, 20), _red);
    expect(_pixel(pixels, 5, 5), [0, 255, 0, 255]);
    expect(_pixel(pixels, 35, 35), [0, 255, 0, 255]);
    svg.dispose();
  });

  test('a game draws nothing into its own canvas before its renderer is '
      'ready, but does into a snapshot', () async {
    final svg = RasterizerSvg.fromBytes(_square);
    final game = _Game()..onGameResize(Vector2.all(_size.toDouble()));
    game.add(RasterizerSvgComponent(svg: svg, size: Vector2.all(10)));
    game.add(
      _Snapshot(
        children: [
          RasterizerSvgComponent(
            svg: svg,
            position: Vector2(20, 20),
            size: Vector2.all(10),
          ),
        ],
      ),
    );
    // Loaded and mounted, without a GameWidget.
    await game.start();
    expect(game.rasterizer, isNull);
    final pixels = await _picture(game.render);
    expect(_pixel(pixels, 5, 5), _clear);
    expect(_pixel(pixels, 25, 25), _red);
    await game.rasterizerReady;
    game.onRemove();
    svg.dispose();
  });

  test(
    'the canvas renderer draws an SVG imported for the mesh renderer',
    () async {
      useCanvasRenderer();
      final svg = RasterizerSvg.debugFromBytes(
        _square,
        VectorRasterizerBackend.mesh,
      );
      final game = await _gameWith(svg);
      expect(game.rasterizer!.backend, VectorRasterizerBackend.canvas);
      final pixels = await _picture(game.render);
      expect(_pixel(pixels, 5, 5), _red);
      expect(_pixel(pixels, 15, 15), _clear);
      game.onRemove();
      svg.dispose();
    },
    skip: skipImportOnWeb(VectorRasterizerBackend.mesh),
  );

  test("an SVG that dart:ui can't parse draws nothing with dart:ui, and warns "
      'once', () async {
    final messages = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => messages.add(message);
    addTearDown(() => debugPrint = print);
    useCanvasRenderer();
    final svg = RasterizerSvg.debugFromBytes(
      _undecodable,
      VectorRasterizerBackend.mesh,
    );
    final game = await _gameWith(svg);
    for (var i = 0; i < 2; i++) {
      final pixels = await _picture((canvas) {
        svg.render(canvas, Vector2.all(10));
        game.render(canvas);
      });
      expect(_pixel(pixels, 5, 5), _clear);
    }
    expect(game.rasterizerFrame!.runs, isEmpty);
    expect(
      messages.where((m) => m!.contains("couldn't be parsed")),
      hasLength(1),
    );
    game.onRemove();
    svg.dispose();
  }, skip: skipImportOnWeb(VectorRasterizerBackend.mesh));

  test("an SVG imported for another renderer than the game's draws its "
      'paths with dart:ui, and warns once', () async {
    final messages = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => messages.add(message);
    addTearDown(() => debugPrint = print);
    // The game draws with the mesh renderer where it's supported.
    final svg = RasterizerSvg.debugFromBytes(
      _square,
      VectorRasterizerBackend.gpu,
    );
    final game = await _gameWith(svg);
    for (var i = 0; i < 2; i++) {
      final pixels = await _picture(game.render);
      expect(_pixel(pixels, 5, 5), _red);
      expect(_pixel(pixels, 15, 15), _clear);
    }
    final mismatched =
        game.rasterizer!.backend != VectorRasterizerBackend.canvas;
    expect(
      messages.where((m) => m!.contains('so it draws its paths with dart:ui')),
      hasLength(mismatched ? 1 : 0),
    );
    svg.dispose();
  }, skip: skipImportOnWeb(VectorRasterizerBackend.gpu));

  test('an SVG with an empty rect adds nothing to a frame', () async {
    final svg = RasterizerSvg.debugFromBytes(
      _empty,
      VectorRasterizerBackend.canvas,
    );
    expect(svg.rect.isEmpty, isTrue);
    final game = await _gameWith(svg);
    await _picture(game.render);
    expect(game.rasterizerFrame!.runs, isEmpty);
    game.onRemove();
    svg.dispose();
  });
}
