// Checks that RasterizerSvgComponents draw with their paint, which effects
// change, in flutter_tester, with the canvas renderer. From this package's
// folder:
//   flutter test test/paint_test.dart
//
// The paint's alpha fades each path. Its other fields apply to the drawn
// image as a whole, as with a sprite (see rasterizer_gpu's
// rasterizer_canvas_test.dart). Tints and hues are filters that each path
// takes, so tinted components still share a run.

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/game.dart';
import 'package:flame_rasterizer/flame_rasterizer.dart';
import 'package:flutter_test/flutter_test.dart';

const _size = 40;

RasterizerSvg _fromString(String svg) =>
    RasterizerSvg.fromBytes(Uint8List.fromList(utf8.encode(svg)));

// A red square filling its 10 × 10 SVG.
final _svg = _fromString(
  '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"> '
  '<rect width="10" height="10" fill="#ff0000"/></svg>',
);

late RasterizerRenderer _renderer;

/// Draws [draw] into a [RasterizerCanvas] over a new frame.
///
/// Returns how many runs it made, and the frame's pixels, as RGBA.
Future<({int runCount, Uint8List pixels})> _frame(
  void Function(RasterizerCanvas) draw,
) async {
  final recorder = PictureRecorder();
  final frame = _renderer.beginFrame(_size, _size);
  final canvas = RasterizerCanvas()..begin(Canvas(recorder), frame, 1);
  draw(canvas);
  canvas.end();
  frame.render();
  final image = await recorder.endRecording().toImage(_size, _size);
  final data = await image.toByteData();
  image.dispose();
  return (runCount: canvas.runCount, pixels: data!.buffer.asUint8List());
}

/// Returns the pixel at [x], [y] of [pixels], as RGBA.
List<int> _pixel(Uint8List pixels, int x, int y) {
  final i = 4 * (y * _size + x);
  return pixels.sublist(i, i + 4);
}

Paint _faded(double opacity, [Color color = const Color(0xffffffff)]) =>
    Paint()..color = color.withValues(alpha: opacity);

// A custom component that draws an SVG with its paint, which it tints and
// hues as RasterizerSvgComponent does.
class _Own({required this.svg})
    extends PositionComponent
    with HasPaint, ColorTransformEffects {
  final RasterizerSvg svg;

  @override
  void render(Canvas canvas) =>
      svg.render(canvas, Vector2.all(10), overridePaint: paint);
}

// Records its paint's filter each time onChanged is called.
class _Changes({super.svg}) extends RasterizerSvgComponent {
  ColorFilter? filter;

  @override
  void onChanged() {
    super.onChanged();
    filter = paint.colorFilter;
  }
}

void main() {
  setUpAll(() async {
    _renderer = await RasterizerRenderer.create(
      slots: 1,
      backend: RasterizerBackend.canvas,
    );
  });

  group('RasterizerSvgComponent', () {
    Future<({FlameGame game, RasterizerSvgComponent component})> mounted([
      Paint? paint,
    ]) async {
      final component = RasterizerSvgComponent(
        svg: _svg,
        size: Vector2.all(_size.toDouble()),
        paint: paint,
      );
      // Loaded and mounted as GameWidget and flame_test do, without a
      // widget.
      final game = FlameGame()..onGameResize(Vector2.all(_size.toDouble()));
      // ignore: invalid_use_of_internal_member
      await game.load();
      // ignore: invalid_use_of_internal_member
      game.mount();
      game.update(0);
      game.world.add(component);
      await game.ready();
      return (game: game, component: component);
    }

    Future<List<int>> centre(RasterizerSvgComponent component) async {
      final (runCount: _, :pixels) = await _frame(component.renderTree);
      return _pixel(pixels, 20, 20);
    }

    test('draws with its paint', () async {
      final (game: _, :component) = await mounted(_faded(0.25));
      expect((await centre(component))[3], closeTo(64, 1));
    });

    test('an OpacityEffect fades it', () async {
      final (:game, :component) = await mounted();
      expect((await centre(component))[3], 255);
      component.add(OpacityEffect.to(0.5, EffectController(duration: 1)));
      await game.ready();
      game.update(1);
      expect(component.opacity, closeTo(0.5, 1e-6));
      expect((await centre(component))[3], closeTo(128, 1));
    });

    test('a ColorEffect tints it', () async {
      final (:game, :component) = await mounted();
      component.add(
        ColorEffect(
          const Color(0xff0000ff),
          EffectController(duration: 1),
        ),
      );
      await game.ready();
      game.update(1);
      expect(await centre(component), [0, 0, 255, 255]);
    });

    test('components tinted and hued by effects share a run', () async {
      final (:game, component: a) = await mounted();
      // Over a, which fills the frame: b at the bottom left, c at the top
      // right.
      final b = RasterizerSvgComponent(
        svg: _svg,
        position: Vector2(0, 20),
        size: Vector2.all(10),
      );
      final c = RasterizerSvgComponent(
        svg: _svg,
        position: Vector2(20, 0),
        size: Vector2.all(10),
      );
      game.world.addAll([b, c]);
      await game.ready();
      a.add(
        ColorEffect(
          const Color(0xff0000ff),
          EffectController(duration: 1),
          opacityTo: 0.8,
        ),
      );
      b.add(HueEffect.to(1, EffectController(duration: 1)));
      c.add(
        ColorEffect(
          const Color(0xff00ff00),
          EffectController(duration: 2),
          opacityTo: 0.5,
        ),
      );
      await game.ready();
      game.update(0.5);
      expect(c.paint.colorFilter, isNotNull);
      final (runCount: runs, :pixels) = await _frame((canvas) {
        for (final component in [a, b, c]) {
          component.renderTree(canvas);
        }
      });
      expect(runs, 1);
      // Each keeps its own tint or hue in the shared run: it draws as it
      // does alone, not in the SVG's red.
      for (final (:component, :x, :y) in [
        (component: a, x: 35, y: 35),
        (component: b, x: 5, y: 25),
        (component: c, x: 25, y: 5),
      ]) {
        final (runCount: _, pixels: alone) = await _frame(
          component.renderTree,
        );
        expect(_pixel(alone, x, y), isNot([255, 0, 0, 255]));
        expect(_pixel(pixels, x, y), _pixel(alone, x, y));
      }
    });

    test('a component of its own with ColorTransformEffects makes filters '
        'that RasterizerCanvas reads back', () async {
      final own = _Own(svg: _svg)..tint(const Color(0xff0000ff));
      expect(RasterizerColorTransform.of(own.paint.colorFilter!), isNotNull);
      own.hue = 1;
      expect(RasterizerColorTransform.of(own.paint.colorFilter!), isNotNull);
    });

    test('a HueEffect shifts its hue', () async {
      final (:game, :component) = await mounted();
      component.add(HueEffect.to(2.0943951, EffectController(duration: 1)));
      await game.ready();
      game.update(1);
      // A third of a turn takes red near green.
      final [r, g, b, a] = await centre(component);
      expect(g, greaterThan(r));
      expect(g, greaterThan(b));
      expect(a, 255);
    });

    test("onChanged sees a hue's filter, which a run can read", () {
      final component = _Changes(svg: _svg)..hue = 1;
      expect(RasterizerColorTransform.of(component.filter!), isNotNull);
      component.hue = 0;
      expect(component.filter, isNull);
    });
  });
}
