import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame_vector_rasterizer/src/has_vector_rasterizer.dart'
    show HasVectorRasterizer;
import 'package:vector_rasterizer/vector_rasterizer.dart';

/// A Flame [WidgetComponent] that also paints its widget in a game with
/// [HasVectorRasterizer].
///
/// Once the game's renderer is ready, a plain [WidgetComponent] paints
/// nothing, and its widget gets no taps, focus or semantics. This component
/// ends the current run and paints its widget into the game's own canvas
/// ([VectorRasterizerCanvas.canvas]), between the components drawn before and
/// after it. Each one drawn between vector content costs one more run.
class RasterizerWidgetComponent({
  required super.widget,
  super.constraints,
  super.size,
  super.position,
  super.scale,
  super.angle,
  super.nativeAngle,
  super.anchor,
  super.children,
  super.priority,
  super.key,
}) extends WidgetComponent {
  /// Creates a component that hosts [widget], as [WidgetComponent.new] does.
  this;

  // Unwraps each game's canvas, as a game with HasVectorRasterizer nested in
  // another one wraps the outer game's canvas.
  @override
  void render(Canvas canvas) {
    var currentCanvas = canvas;
    while (currentCanvas is VectorRasterizerCanvas) {
      currentCanvas.endRun();
      currentCanvas = currentCanvas.canvas;
    }
    super.render(currentCanvas);
  }
}
