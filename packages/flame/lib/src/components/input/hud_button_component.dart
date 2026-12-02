import 'package:flame/components.dart';
import 'package:flame/input.dart';

/// The [HudButtonComponent] bundles two [PositionComponent]s, one that shows
/// when the button is being pressed, and one that shows otherwise.
///
/// Note: You have to set the [button] in [onLoad] if you are not passing it in
/// through the constructor.
class HudButtonComponent({
  super.button,
  super.buttonDown,
  HudMargin? margin,
  Function()? super.onPressed,
  Function()? super.onReleased,
  Function()? super.onCancelled,
  super.position,
  Vector2? size,
  super.scale,
  super.angle,
  super.anchor,
  super.children,
  super.priority,
}) extends ButtonComponent with HasGameRef, ComponentViewportMargin {
  this
    : super(
        size: size ?? button?.size,
      ) {
    this.margin = margin;
  }
}
