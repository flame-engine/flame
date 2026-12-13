import 'package:flame/components.dart';

/// The [HudMarginComponent] positions itself by a [HudMargin] to the edges of
/// its parent instead of by an absolute position, so if the parent is resized
/// the component moves to keep its margin.
///
/// The margin is measured to the edge of the component, not to its anchor.
///
/// If no [margin] is set, the component keeps its position.
class HudMarginComponent({
  HudMargin? margin,
  super.position,
  super.size,
  super.scale,
  super.angle,
  super.anchor,
  super.children,
  super.priority,
  super.key,
}) extends PositionComponent with ComponentViewportMargin {
  this
    : assert(
        margin != null || position != null,
        'Either margin or position must be defined',
      ) {
    this.margin = margin;
  }
}
