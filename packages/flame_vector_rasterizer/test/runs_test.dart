// Checks how a game with HasVectorRasterizer splits its runs, in
// flutter_tester, with the canvas renderer, or the mesh renderer under
// `--enable-impeller --enable-flutter-gpu`. From this package's folder:
//   flutter test test/runs_test.dart
//
// A clip, and the restore that undoes it, end the run, so that the run's
// image is clipped as its components were. Opacity, tint and hue effects
// don't: components that differ only by them share a run, and draw as they
// do in a plain FlameGame.

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/game.dart';
import 'package:flame_vector_rasterizer/flame_vector_rasterizer.dart';
import 'package:flutter_test/flutter_test.dart';

const _size = 40;

RasterizerSvg _fromColor(String color) => RasterizerSvg.fromBytes(
  Uint8List.fromList(
    utf8.encode(
      '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"> '
      '<rect width="10" height="10" fill="$color"/></svg>',
    ),
  ),
);

// Squares filling their 10 × 10 SVGs.
final _red = _fromColor('#ff0000');
final _green = _fromColor('#00ff00');

class _Game() extends FlameGame with HasVectorRasterizer;

/// Returns a game [_size] wide whose world has [components], with its
/// renderer ready, or a plain FlameGame without [rasterizer].
///
/// The camera looks at the world's origin, in the game's centre.
Future<FlameGame> _game(
  List<Component> components, {
  bool rasterizer = true,
}) async {
  final game = (rasterizer ? _Game() : FlameGame())
    ..onGameResize(Vector2.all(_size.toDouble()));
  // Removing a game twice is harmless, so tests can still remove theirs.
  addTearDown(game.onRemove);
  await game.start();
  game.world.addAll(components);
  await game.ready();
  if (game is HasVectorRasterizer) {
    await game.rasterizerReady;
  }
  return game;
}

/// Returns [game]'s frame, as RGBA.
Future<Uint8List> _render(FlameGame game) async {
  final recorder = PictureRecorder();
  game.render(Canvas(recorder));
  final image = await recorder.endRecording().toImage(_size, _size);
  final data = await image.toByteData();
  image.dispose();
  return data!.buffer.asUint8List();
}

/// Returns the pixel at [x], [y] of [pixels], as RGBA.
List<int> _pixel(Uint8List pixels, int x, int y) {
  final i = 4 * (y * _size + x);
  return pixels.sublist(i, i + 4);
}

/// Matches a pixel within 2 of [expected] in each channel.
Matcher _near(List<int> expected) =>
    pairwiseCompare(expected, (int e, int a) => (e - a).abs() <= 2, 'near');

/// Returns [svg] drawn 10 × 10, centred at [x], 0.
RasterizerSvgComponent _at(RasterizerSvg svg, double x) =>
    RasterizerSvgComponent(
      svg: svg,
      position: Vector2(x, 0),
      size: Vector2.all(10),
      anchor: Anchor.center,
    );

void main() {
  test('a ClipComponent clips its SVGs, and ends the run before and after '
      'them', () async {
    final game = await _game([
      _at(_green, -15),
      // A 10 × 10 clip, centred, over the red SVG drawn 20 × 20.
      ClipComponent.rectangle(
        position: Vector2.all(-5),
        size: Vector2.all(10),
        children: [
          RasterizerSvgComponent(
            svg: _red,
            position: Vector2.all(5),
            size: Vector2.all(20),
            anchor: Anchor.center,
          ),
        ],
      ),
      _at(_green, 15),
    ]);
    final pixels = await _render(game);
    expect(_pixel(pixels, 20, 20), [255, 0, 0, 255]);
    // Outside the clip, where the red SVG would draw without it.
    expect(_pixel(pixels, 12, 20), [0, 0, 0, 0]);
    expect(_pixel(pixels, 20, 12), [0, 0, 0, 0]);
    expect(_pixel(pixels, 27, 27), [0, 0, 0, 0]);
    // The SVGs before and after the clip, which doesn't clip them.
    expect(_pixel(pixels, 5, 20), [0, 255, 0, 255]);
    expect(_pixel(pixels, 35, 20), [0, 255, 0, 255]);
    expect((game as HasVectorRasterizer).rasterizerFrame!.runs, hasLength(3));
  });

  test('components faded, tinted and hued by effects share a run, and draw '
      'as in a plain FlameGame', () async {
    List<Component> components() => [
      _at(_red, -12)..add(OpacityEffect.to(0.5, EffectController(duration: 1))),
      _at(_red, 0)..add(
        ColorEffect(
          const Color(0xff0000ff),
          EffectController(duration: 1),
          opacityTo: 0.8,
        ),
      ),
      _at(_red, 12)..add(HueEffect.to(1, EffectController(duration: 1))),
    ];
    final game = await _game(components());
    final plain = await _game(components(), rasterizer: false);
    for (final g in [game, plain]) {
      g.update(1);
    }
    final pixels = await _render(game);
    final expected = await _render(plain);
    expect((game as HasVectorRasterizer).rasterizerFrame!.runs, hasLength(1));
    for (final x in [8, 20, 32]) {
      // Each keeps its own effect in the shared run.
      expect(_pixel(expected, x, 20), isNot([255, 0, 0, 255]));
      expect(_pixel(pixels, x, 20), _near(_pixel(expected, x, 20)));
    }
  });
}
