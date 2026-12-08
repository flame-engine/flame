import 'package:flame/components.dart' as flame;
import 'package:flutter/painting.dart';

/// {@template preview_rectangle_component}
/// The Flame component that previews a rectangle component.
///
/// Flame's `RectangleComponent` has no rounded corners, so this one draws
/// a rounded rectangle when it has a [cornerRadius], the same way the
/// generated code does.
/// {@endtemplate}
class PreviewRectangleComponent() extends flame.RectangleComponent {
  /// {@macro preview_rectangle_component}
  this;

  /// The radius of the corners; square corners when zero.
  double cornerRadius = 0;

  @override
  void render(Canvas canvas) {
    if (cornerRadius <= 0) {
      super.render(canvas);
      return;
    }
    if (!renderShape) {
      return;
    }
    final rrect = RRect.fromRectAndRadius(
      size.toRect(),
      Radius.circular(cornerRadius),
    );
    for (final paint in hasPaintLayers ? paintLayers : [paint]) {
      canvas.drawRRect(rrect, paint);
    }
  }
}
