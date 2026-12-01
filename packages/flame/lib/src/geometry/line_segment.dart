import 'dart:math';

import 'package:flame/extensions.dart';
import 'package:flame/src/geometry/line.dart';
import 'package:flame/src/math/solve_quadratic.dart';

/// A [LineSegment] represent a segment of an infinitely long line, it is the
/// segment between the [from] and [to] vectors (inclusive).
class LineSegment(final Vector2 from, final Vector2 to) {
  /// Creates a [LineSegment] starting at a given a [start] point and following
  /// a certain [direction] for a given [length].
  LineSegment.withLength({
    required Vector2 start,
    required Vector2 direction,
    required double length,
  }) : this(start, start + direction.normalized() * length);

  factory LineSegment.zero() => LineSegment(Vector2.zero(), Vector2.zero());

  /// A unit vector representing the direction of the line segment.
  Vector2 get direction => (to - from)..normalize();

  /// The length of the line segment.
  double get length => (to - from).length;

  /// The point in the center of this line segment.
  Vector2 get midpoint => (from + to)..scale(0.5);

  /// Spreads points evenly along the line segment.
  /// A number of points [amount] are returned; the edges are not included.
  List<Vector2> spread(int amount) {
    if (amount < 0) {
      throw ArgumentError('Amount must be non-negative');
    }
    if (amount == 0) {
      return [];
    }

    final step = length / (amount + 1);
    return [
      for (var i = 1; i <= amount; i++) from + direction * (i * step),
    ];
  }

  /// Returns a new [LineSegment] translated by a given displacement [offset].
  LineSegment translate(Vector2 offset) {
    return LineSegment(from + offset, to + offset);
  }

  /// Returns a new [LineSegment] with same direction but extended by [amount]
  /// on both sides.
  LineSegment inflate(double amount) {
    final direction = this.direction;
    return LineSegment(from - direction * amount, to + direction * amount);
  }

  /// Returns a new [LineSegment] with same direction but reduced by [amount]
  /// on both sides.
  LineSegment deflate(double amount) {
    return inflate(-amount);
  }

  /// Returns an empty list if there are no intersections between the segments.
  /// If the segments intersect in a single point, that point is returned in a
  /// list with a single element.
  /// If the segments are collinear and overlap, the end points of the
  /// overlapping section are returned.
  List<Vector2> intersections(LineSegment otherSegment) {
    const epsilon = 0.01;
    final otherFrom = otherSegment.from;
    final otherTo = otherSegment.to;
    if (max(from.x, to.x) + epsilon < min(otherFrom.x, otherTo.x) ||
        min(from.x, to.x) - epsilon > max(otherFrom.x, otherTo.x) ||
        max(from.y, to.y) + epsilon < min(otherFrom.y, otherTo.y) ||
        min(from.y, to.y) - epsilon > max(otherFrom.y, otherTo.y)) {
      return const [];
    }
    final a1 = to.y - from.y;
    final b1 = from.x - to.x;
    final c1 = to.y * from.x - from.y * to.x;
    final a2 = otherTo.y - otherFrom.y;
    final b2 = otherFrom.x - otherTo.x;
    final c2 = otherTo.y * otherFrom.x - otherFrom.y * otherTo.x;
    final determinant = a1 * b2 - a2 * b1;
    if (determinant != 0) {
      // The lines are not parallel
      final intersection = Vector2(
        (b2 * c1 - b1 * c2) / determinant,
        (a1 * c2 - a2 * c1) / determinant,
      );
      if (containsPoint(intersection) &&
          otherSegment.containsPoint(intersection)) {
        // The intersection point is on both line segments
        return [intersection];
      }
    } else {
      // In here we know that the lines are parallel
      final overlaps = {
        if (otherSegment.containsPoint(from)) from,
        if (otherSegment.containsPoint(to)) to,
        if (containsPoint(otherSegment.from)) otherSegment.from,
        if (containsPoint(otherSegment.to)) otherSegment.to,
      };
      if (overlaps.isNotEmpty) {
        return overlaps.toList(growable: false);
      }
    }
    return const [];
  }

  /// Returns the points where this segment crosses the edge of the circle with
  /// the given [center] and [radius].
  ///
  /// This can be an empty list (if they don't intersect), one point (if the
  /// segment only crosses the edge once) or two points (if the segment is
  /// secant, or tangent in which case the two points are equal).
  /// If [from] lies on the edge of the circle it doesn't count as an
  /// intersection.
  List<Vector2> circleIntersections(Vector2 center, double radius) {
    // A point on a line is `from + t*(to - from)`. We're trying to solve the
    // equation `‖point - center‖² == radius²`. Or, denoting `Δ₂₁ = to - from`
    // and `Δ₁₀ = from - center`, the equation is `‖t*Δ₂₁ + Δ₁₀‖² == radius²`.
    // Expanding the norm, this becomes a square equation in `t`:
    // `t²Δ₂₁² + 2tΔ₂₁Δ₁₀ + Δ₁₀² - radius² == 0`.
    _delta21
      ..setFrom(to)
      ..sub(from);
    _delta10
      ..setFrom(from)
      ..sub(center);
    final a = _delta21.length2;
    final b = 2 * _delta21.dot(_delta10);
    final c = _delta10.length2 - radius * radius;

    return solveQuadratic(a, b, c)
        .where((t) => t > 0 && t <= 1)
        .map((t) => from.clone()..addScaled(_delta21, t))
        .toList();
  }

  static final Vector2 _delta21 = Vector2.zero();
  static final Vector2 _delta10 = Vector2.zero();

  /// Whether the given [point] lies in this line segment, within [epsilon] of
  /// it.
  bool containsPoint(Vector2 point, {double epsilon = 0.01}) {
    final deltaX = to.x - from.x;
    final deltaY = to.y - from.y;
    final pointX = point.x - from.x;
    final pointY = point.y - from.y;
    final length = sqrt(deltaX * deltaX + deltaY * deltaY);
    if (length == 0) {
      return pointX * pointX + pointY * pointY <= epsilon * epsilon;
    }

    // Both products are distances times the length of the segment, so compare
    // them with epsilon scaled the same way. A fixed tolerance rejected the
    // rounding error of 32-bit vectors on long segments, and missed their
    // intersections.
    final tolerance = epsilon * length;

    // The distance from the line, times the length.
    final crossProduct = pointY * deltaX - pointX * deltaY;
    if (crossProduct.abs() > tolerance) {
      return false;
    }

    // The distance along the line from [from], times the length.
    final dotProduct = pointX * deltaX + pointY * deltaY;
    return dotProduct >= -tolerance &&
        dotProduct <= length * length + tolerance;
  }

  bool pointsAt(Line line) {
    final result = toLine().intersections(line);
    if (result.isNotEmpty) {
      final delta = to - from;
      final intersection = result.first;
      final intersectionDelta = intersection - to;
      // Whether the two points [from] and [through] forms a ray that points on
      // the line represented by this object
      if (delta.x.sign == intersectionDelta.x.sign &&
          delta.y.sign == intersectionDelta.y.sign) {
        return true;
      }
    }
    return false;
  }

  Line toLine() => Line.fromPoints(from, to);

  @override
  String toString() {
    return '[$from, $to]';
  }
}
