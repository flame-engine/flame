import 'package:meta/meta.dart';

/// The distances from the edges of a parent that a HUD component keeps when
/// the parent is resized.
///
/// Like Flutter's `Positioned`, only the sides that are set are used. At most
/// one of [left] and [right] and at most one of [top] and [bottom] can be set.
/// On an axis where neither side is set, the component keeps its position.
///
/// The margin is measured to the edge of the component, not to its anchor.
@immutable
class const HudMargin({
  /// The distance from the left edge of the parent.
  final double? left,

  /// The distance from the top edge of the parent.
  final double? top,

  /// The distance from the right edge of the parent.
  final double? right,

  /// The distance from the bottom edge of the parent.
  final double? bottom,
}) {
  this
    : assert(
        left == null || right == null,
        'Only one of left and right can be set',
      ),
      assert(
        top == null || bottom == null,
        'Only one of top and bottom can be set',
      );

  @override
  bool operator ==(Object other) {
    return other is HudMargin &&
        left == other.left &&
        top == other.top &&
        right == other.right &&
        bottom == other.bottom;
  }

  @override
  int get hashCode => Object.hash(left, top, right, bottom);

  @override
  String toString() {
    return 'HudMargin(left: $left, top: $top, right: $right, bottom: $bottom)';
  }
}
