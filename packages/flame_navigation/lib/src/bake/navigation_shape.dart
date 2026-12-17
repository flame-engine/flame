import 'package:flame/extensions.dart';
import 'package:flame_navigation/src/core/navigation_area.dart';

/// A shape in world coordinates that is baked into a navigation grid, either
/// as an obstacle or as an [area] that is cheaper or more expensive to walk
/// over, see [NavigationArea].
sealed class NavigationShape() {
  /// Creates a shape, which is a [NavigationPolygon] or a
  /// [NavigationCircle].
  this;

  /// The area that the cells covered by the shape belong to, which is
  /// [NavigationArea.blocked] for obstacles.
  int get area;

  /// Whether the shape blocks the cells that it covers.
  bool get isObstacle => area == NavigationArea.blocked;

  /// The rectangle that contains the whole shape.
  Rect get bounds;
}

/// A [NavigationShape] in the form of a polygon, whose [vertices] can go in
/// either direction and can make it concave.
class NavigationPolygon(
  /// The vertices of the polygon, in world coordinates.
  final List<Vector2> vertices, {
  @override final int area = NavigationArea.blocked,
}) extends NavigationShape {
  /// Creates a polygon with the given [vertices], which are not copied.
  this
    : assert(vertices.length >= 3, 'A polygon needs at least 3 vertices'),
      assert(_isShapeArea(area), 'Not an area for a shape: $area');

  /// Creates a polygon that covers the given [rect].
  NavigationPolygon.rect(Rect rect, {int area = NavigationArea.blocked})
    : this([
        Vector2(rect.left, rect.top),
        Vector2(rect.right, rect.top),
        Vector2(rect.right, rect.bottom),
        Vector2(rect.left, rect.bottom),
      ], area: area);

  @override
  Rect get bounds {
    var left = double.infinity;
    var top = double.infinity;
    var right = double.negativeInfinity;
    var bottom = double.negativeInfinity;
    for (final vertex in vertices) {
      if (vertex.x < left) {
        left = vertex.x;
      }
      if (vertex.x > right) {
        right = vertex.x;
      }
      if (vertex.y < top) {
        top = vertex.y;
      }
      if (vertex.y > bottom) {
        bottom = vertex.y;
      }
    }
    return Rect.fromLTRB(left, top, right, bottom);
  }
}

/// A [NavigationShape] in the form of a circle.
class NavigationCircle(
  /// The center of the circle, in world coordinates.
  final Vector2 center,

  /// The radius of the circle, in world units.
  final double radius, {
  @override final int area = NavigationArea.blocked,
}) extends NavigationShape {
  /// Creates a circle with the given [center], which is not copied, and
  /// [radius].
  this
    : assert(radius >= 0, 'The radius cannot be negative'),
      assert(_isShapeArea(area), 'Not an area for a shape: $area');

  @override
  Rect get bounds => Rect.fromCircle(
    center: Offset(center.x, center.y),
    radius: radius,
  );
}

/// Whether a shape can mark its cells with the given [area].
bool _isShapeArea(int area) =>
    area == NavigationArea.blocked || NavigationArea.isWalkable(area);
