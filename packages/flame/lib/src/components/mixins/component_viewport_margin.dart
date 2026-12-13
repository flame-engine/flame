import 'package:flame/components.dart';
import 'package:flame/src/effects/provider_interfaces.dart';
import 'package:flame/src/game/notifying_vector2.dart';
import 'package:meta/meta.dart';

/// The [ComponentViewportMargin] positions itself by a [HudMargin] to the
/// edges of its parent instead of by an absolute position, so if the parent is
/// resized the component moves to keep its margin.
///
/// The parent has to provide a size, for example the camera's viewport or a
/// [PositionComponent].
///
/// If no [margin] is set, the component keeps its position.
// TODO(Lukas): Rename this since it isn't necessarily related to the viewport.
mixin ComponentViewportMargin on PositionComponent {
  HudMargin? _margin;
  Vector2? _parentSize;

  /// The margin to the edges of the parent, which is used instead of the
  /// position on the axes where it has a side set.
  HudMargin? get margin => _margin;
  set margin(HudMargin? value) {
    _margin = value;
    _updatePosition();
  }

  @override
  void onParentResize(Vector2 maxSize) {
    super.onParentResize(maxSize);
    if (!identical(maxSize, _parentSize)) {
      _stopListeningToParentSize();
      _parentSize = maxSize;
      if (maxSize is NotifyingVector2) {
        maxSize.addListener(_updatePosition);
      }
    }
    _updatePosition();
  }

  @override
  @mustCallSuper
  void onMount() {
    super.onMount();
    assert(
      parent is ReadOnlySizeProvider,
      'The parent of a component with a margin needs to provide a size, for '
      'example by being a PositionComponent.',
    );
    size.addListener(_updatePosition);
  }

  @override
  @mustCallSuper
  void onRemove() {
    size.removeListener(_updatePosition);
    _stopListeningToParentSize();
    _parentSize = null;
    super.onRemove();
  }

  void _stopListeningToParentSize() {
    final parentSize = _parentSize;
    if (parentSize is NotifyingVector2) {
      parentSize.removeListener(_updatePosition);
    }
  }

  void _updatePosition() {
    final margin = _margin;
    final parentSize = _parentSize;
    if (margin == null || parentSize == null) {
      return;
    }
    final scaledSize = this.scaledSize;
    position.setValues(
      _axisPosition(
        start: margin.left,
        end: margin.right,
        parentSize: parentSize.x,
        size: scaledSize.x,
        anchor: anchor.x,
        current: position.x,
      ),
      _axisPosition(
        start: margin.top,
        end: margin.bottom,
        parentSize: parentSize.y,
        size: scaledSize.y,
        anchor: anchor.y,
        current: position.y,
      ),
    );
  }

  static double _axisPosition({
    required double? start,
    required double? end,
    required double parentSize,
    required double size,
    required double anchor,
    required double current,
  }) {
    if (start != null) {
      return start + anchor * size;
    } else if (end != null) {
      return parentSize - end - (1 - anchor) * size;
    }
    return current;
  }
}
