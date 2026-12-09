import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame_vector_rasterizer/src/has_vector_rasterizer.dart'
    show HasVectorRasterizer;
import 'package:vector_rasterizer/vector_rasterizer.dart';

/// A Flame [WidgetComponent] that also paints its widget in a game with
/// [HasVectorRasterizer].
///
/// Flame paints a [WidgetComponent]'s widget only into the game's own canvas.
/// Once the game's renderer is ready, its components draw into a
/// [VectorRasterizerCanvas] instead, so a plain [WidgetComponent] stops
/// painting its widget, and the widget stops getting taps, focus and semantics.
/// This component ends the canvas's current run, then paints its widget into
/// the game's own canvas ([VectorRasterizerCanvas.canvas]), and does so for
/// each game with [HasVectorRasterizer] that it's nested in. The widget then
/// lands between the components drawn before and after it, as in Flame.
///
/// Each one drawn between two pieces of vector content splits a run in two,
/// which costs the renderer one more run.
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
