import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame_vector_rasterizer/src/color_transform_effects.dart';
import 'package:flame_vector_rasterizer/src/rasterizer_svg.dart';
import 'package:vector_rasterizer/vector_rasterizer.dart';

/// A [PositionComponent] that draws a [RasterizerSvg] stretched to its size,
/// as a [SpriteComponent] draws its sprite.
///
/// It draws the SVG with its [paint], so [OpacityEffect], [ColorEffect] and
/// [HueEffect] work on it:
/// - Opacity fades each path on its own, so overlapping paths show through
///   each other, unlike in a sprite.
/// - Components that differ only in opacity, `tint` or hue share a run (see
///   [VectorRasterizerCanvas]), so fading and tinting many costs little.
/// - The paint's other fields apply to the whole SVG, as to a sprite, and
///   start a new run.
///
/// It ignores [paintLayers]. See [RasterizerSvg.render] for how it draws.
class RasterizerSvgComponent({
  /// The SVG to draw, or null to draw nothing.
  var RasterizerSvg? svg,
  Paint? paint,
  super.position,
  Vector2? size,
  super.scale,
  super.angle,
  super.nativeAngle,
  super.anchor,
  super.children,
  super.priority,
  super.key,
}) extends PositionComponent with HasPaint, ColorTransformEffects {
  /// Creates a component that draws [svg] with [paint].
  ///
  /// [size] defaults to the SVG's size, as a [SpriteComponent]'s defaults to
  /// its sprite's. Setting another [svg] later doesn't change the size.
  this : super(size: size ?? svg?.size) {
    if (paint != null) {
      this.paint = paint;
    }
  }

  @override
  void render(Canvas canvas) => svg?.render(canvas, size, overridePaint: paint);
}
