import 'dart:math' show Random, max, min;
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/experimental.dart' as flame show Rectangle;
import 'package:flame/geometry.dart';
import 'package:flame/src/extensions/matrix4.dart';
import 'package:flame/src/extensions/offset.dart';
import 'package:flame/src/extensions/vector2.dart';
import 'package:flame/src/math/random_fallback.dart';

export 'dart:ui' show Rect;

extension RectExtension on Rect {
  /// Creates an [Offset] from this [Rect]
  Offset toOffset() => Offset(width, height);

  /// Creates a [Vector2] starting in top left and going to (width, height).
  Vector2 toVector2() => Vector2(width, height);

  /// Converts this [Rect] into a [math.Rectangle].
  math.Rectangle toMathRectangle() => math.Rectangle(left, top, width, height);

  /// Converts this [Rect] into a [flame.Rectangle].
  flame.Rectangle toFlameRectangle() =>
      flame.Rectangle.fromLTWH(left, top, width, height);

  /// Converts this [Rect] into a [RectangleComponent].
  RectangleComponent toRectangleComponent() {
    return RectangleComponent.fromRect(this);
  }

  /// Whether this [Rect] contains a [Vector2] point or not
  bool containsPoint(Vector2 point) => contains(point.toOffset());

  /// Whether the segment formed by [pointA] and [pointB] intersects this [Rect]
  bool intersectsSegment(Vector2 pointA, Vector2 pointB) {
    return min(pointA.x, pointB.x) <= right &&
        min(pointA.y, pointB.y) <= bottom &&
        max(pointA.x, pointB.x) >= left &&
        max(pointA.y, pointB.y) >= top;
  }

  /// Whether the [LineSegment] intersects the [Rect]
  bool intersectsLineSegment(LineSegment segment) {
    return intersectsSegment(segment.from, segment.to);
  }

  /// Returns a list of [Vector2] vertices representing the four corners
  /// in clockwise order.
  List<Vector2> toVertices() {
    return [
      topLeft.toVector2(),
      topRight.toVector2(),
      bottomRight.toVector2(),
      bottomLeft.toVector2(),
    ];
  }

  /// Create the smallest [Rect] that has all of the [offsets] within it or on
  /// its edges.
  static Rect smallestContaining(List<Offset> offsets) {
    if (offsets.isEmpty) {
      return .zero;
    }
    var left = offsets.first.dx;
    var top = offsets.first.dy;
    var right = left;
    var bottom = top;
    for (var i = 1; i < offsets.length; i++) {
      final offset = offsets[i];
      if (offset.dx < left) {
        left = offset.dx;
      } else if (offset.dx > right) {
        right = offset.dx;
      }
      if (offset.dy < top) {
        top = offset.dy;
      } else if (offset.dy > bottom) {
        bottom = offset.dy;
      }
    }
    return Rect.fromLTRB(left, top, right, bottom);
  }

  /// Transform Rect using the transformation defined by [matrix].
  ///
  /// The result is the smallest [Rect] that contains the four transformed
  /// corners.
  ///
  /// **Note:** Rotation matrices will increase the size of the [Rect] but they
  /// will not rotate it as [Rect] does not have any rotational values.
  ///
  /// **Note:** A negative scale mirrors the [Rect], the result still has a
  /// non-negative width and height.
  ///
  /// **Note:** The transformation will always happen from the center of the
  /// `Rect`.
  Rect transform(Matrix4 matrix) {
    // For performance reasons we are using the same logic from
    // `Matrix4.transform2` but without the extra overhead of creating vectors.
    final m11 = matrix.m11;
    final m12 = matrix.m12;
    final m21 = matrix.m21;
    final m22 = matrix.m22;
    final leftX = left * m11 + matrix.m41;
    final leftY = left * m12 + matrix.m42;
    final rightX = right * m11 + matrix.m41;
    final rightY = right * m12 + matrix.m42;
    final topX = top * m21;
    final topY = top * m22;
    final bottomX = bottom * m21;
    final bottomY = bottom * m22;
    return Rect.fromLTRB(
      min(leftX, rightX) + min(topX, bottomX),
      min(leftY, rightY) + min(topY, bottomY),
      max(leftX, rightX) + max(topX, bottomX),
      max(leftY, rightY) + max(topY, bottomY),
    );
  }

  /// Displaces this [Rect] by the given [delta] displacement vector,
  /// returning a new [Rect] instance. Equivalent to [shift] or [translate].
  Rect displace(Vector2 delta) {
    return shift(delta.toOffset());
  }

  /// Generates a random point within the bounds of this [Rect].
  Vector2 randomPoint([Random? random]) {
    final randomGenerator = random ?? randomFallback;
    return Vector2(
      left + randomGenerator.nextDouble() * width,
      top + randomGenerator.nextDouble() * height,
    );
  }

  /// Creates a [Rect] that represents the bounds of the list [pts].
  static Rect getBounds(List<Vector2> pts) {
    final xPoints = pts.map((e) => e.x);
    final yPoints = pts.map((e) => e.y);

    final minX = xPoints.reduce(min);
    final maxX = xPoints.reduce(max);
    final minY = yPoints.reduce(min);
    final maxY = yPoints.reduce(max);
    return Rect.fromPoints(Offset(minX, minY), Offset(maxX, maxY));
  }

  /// Constructs a [Rect] with a [width] and [height] around the [center] point.
  static Rect fromCenter({
    required Vector2 center,
    required double width,
    required double height,
  }) {
    return Rect.fromLTRB(
      center.x - width / 2,
      center.y - height / 2,
      center.x + width / 2,
      center.y + height / 2,
    );
  }
}
