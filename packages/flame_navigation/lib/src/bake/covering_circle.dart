import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame_navigation/src/bake/navigation_shape.dart';

/// The circle in world coordinates that covers the circle or ellipse that
/// fills the size of the [component].
///
/// Once scaled and rotated by the component and its ancestors, the circle
/// can become any ellipse, even when no single scale is uneven, like a
/// circle that is stretched along one axis, turned, then stretched along
/// another axis. So the radius is the longest half axis of that ellipse,
/// found from where the two radii of the component end up in the world.
NavigationCircle coveringCircle(PositionComponent component, int area) {
  final size = component.size;
  final center = component.absolutePositionOf(size / 2);
  final u = component.absolutePositionOf(Vector2(size.x, size.y / 2)) - center;
  final v = component.absolutePositionOf(Vector2(size.x / 2, size.y)) - center;
  // The largest singular value of the matrix with the columns u and v.
  final uu = u.length2;
  final vv = v.length2;
  final uv = u.dot(v);
  final difference = uu - vv;
  final radius = sqrt(
    (uu + vv + sqrt(difference * difference + 4 * uv * uv)) / 2,
  );
  return NavigationCircle(center, radius, area: area);
}
