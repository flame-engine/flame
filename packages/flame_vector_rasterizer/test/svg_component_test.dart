// Checks RasterizerSvgComponent's size, in flutter_tester. From this
// package's folder:
//   flutter test test/svg_component_test.dart
//
// By default, the component takes its SVG's size, as a SpriteComponent takes
// its sprite's. That's the size of the SVG's rect: its viewBox, or else its
// width and height, or else its paths' bounds, whatever the backend.

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame_vector_rasterizer/flame_vector_rasterizer.dart';
import 'package:flutter_test/flutter_test.dart';

import 'canvas_renderer.dart';

// A 30 × 20 viewBox.
final _svg = Uint8List.fromList(
  utf8.encode(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 30 20"> '
    '<rect width="30" height="20" fill="#ff0000"/></svg>',
  ),
);

// A 4 × 5 rectangle at 2, 3, in an SVG of [attributes].
Uint8List _rectIn(String attributes) => Uint8List.fromList(
  utf8.encode(
    '<svg xmlns="http://www.w3.org/2000/svg" $attributes> '
    '<rect x="2" y="3" width="4" height="5" fill="#ff0000"/></svg>',
  ),
);

void main() {
  test("a RasterizerSvgComponent is its SVG's size by default", () {
    final svg = RasterizerSvg.fromBytes(_svg);
    expect(RasterizerSvgComponent(svg: svg).size, Vector2(30, 20));
    expect(
      RasterizerSvgComponent(svg: svg, size: Vector2.all(8)).size,
      Vector2.all(8),
    );
    expect(RasterizerSvgComponent().size, Vector2.zero());
    expect(RasterizerSvgComponent(nativeAngle: 1).nativeAngle, 1);
    svg.dispose();
  });

  for (final backend in VectorRasterizerBackend.values) {
    test("a ${backend.name} SVG's rect is its viewBox, or else its width and "
        "height, or else its paths' bounds", () {
      for (final (:attributes, :rect) in [
        (
          attributes: 'width="7" height="9" viewBox="1 1 10 20"',
          rect: const Rect.fromLTWH(1, 1, 10, 20),
        ),
        (
          attributes: 'width="7" height="9"',
          rect: const Rect.fromLTWH(0, 0, 7, 9),
        ),
        (
          attributes: 'width="0" height="0"',
          rect: const Rect.fromLTWH(2, 3, 4, 5),
        ),
      ]) {
        final svg = RasterizerSvg.debugFromBytes(_rectIn(attributes), backend);
        expect(svg.rect, rect, reason: attributes);
        expect(svg.size, Vector2(rect.width, rect.height), reason: attributes);
        svg.dispose();
      }
    }, skip: skipImportOnWeb(backend));
  }
}
