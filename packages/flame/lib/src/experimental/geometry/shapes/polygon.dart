import 'dart:math';

import 'package:collection/collection.dart';
import 'package:flame/extensions.dart';
import 'package:flame/math.dart';
import 'package:flame/src/experimental/geometry/shapes/shape.dart';
import 'package:flame/src/game/transform2d.dart';
import 'package:flame/src/math/tmp_vector2.dart';

/// An arbitrary polygon with 3 or more vertices.
///
/// The vertices of the polygon are in the counter-clockwise order, so that the
/// polygon's interior is in your left-hand side as you traverse the polygon's
/// vertices.
///
/// A polygon can be either convex or not, the [containsPoint] method will work
/// in both cases, however, the method used with convex polygon is faster.
class Polygon(var List<Vector2> _vertices, {bool? convex}) extends Shape {
  /// Constructs the polygon from the given list of vertices.
  ///
  /// If the list is not in the counter-clockwise order, then the polygon will
  /// use a reversed copy of it. The given list itself is never reordered.
  ///
  /// If the [convex] flag is provided, then it serves as a hint about whether
  /// the polygon is convex or not. With this flag the user promises that the
  /// vertices are already in the correct CCW order.
  this : assert(_vertices.length >= 3, 'At least 3 vertices are required') {
    if (convex == null) {
      _ensureProperOrientation();
    } else {
      _convex = convex;
    }
  }

  /// Constructs the polygon from the given [contour] of a [Path]
  /// (the first by default).
  ///
  /// A polygon only has straight edges, so the curves of the path are
  /// approximated. The contour is sampled every [sampling] along its length,
  /// and the samples that are not needed to stay within about half of the
  /// [sampling] of the contour are left out. Higher values give fewer vertices
  /// and a looser fit, while straight stretches and the corners between them
  /// are exact whatever the [sampling] is. The given [tolerance] decides
  /// what samples to discard: by default, its value is half the [sampling].
  ///
  /// See [PathMetricExtension.walkContour] for the details of the [sampling]
  /// and [tolerance] parameters.
  factory Polygon.fromPath(
    Path path, {
    int contour = 0,
    double sampling = 1.0,
    double? tolerance,
  }) {
    return Polygon(path.walkContourAt(contour, sampling, tolerance).vertices);
  }

  /// The vertices (corners) of the polygon.
  ///
  /// The user should treat this list as read-only and not attempt to modify
  /// either the list itself or individual points.
  List<Vector2> get vertices => _vertices;

  /// The edges (sides) of the polygon.
  ///
  /// Each i-th edge is equal to the vector difference between the i-th vertex
  /// and the preceding vertex. The number of edges is always equal to the
  /// number of vertices.
  ///
  /// The edges are computed the first time they are needed.
  List<Vector2> get edges => _edges ??= _calculateEdges();
  List<Vector2>? _edges;
  List<Vector2> _calculateEdges() {
    var previousVertex = _vertices.last;
    return _vertices
        .map((Vector2 vertex) {
          final edge = vertex - previousVertex;
          previousVertex = vertex;
          return edge;
        })
        .toList(growable: false);
  }

  /// Checks whether the vertices are listed in the CCW order, and if not
  /// reverses them. In addition, this method also checks whether the polygon
  /// is convex and sets the [_convex] flag accordingly.
  void _ensureProperOrientation() {
    var nInteriorAngles = 0;
    var nExteriorAngles = 0;
    // Two vectors are reused for all the edges, so that the orientation can be
    // checked without creating the list of edges.
    var previousVertex = _vertices.last;
    var edge = Vector2.zero();
    var previousEdge = previousVertex - _vertices[_vertices.length - 2];
    for (final vertex in _vertices) {
      edge
        ..setFrom(vertex)
        ..sub(previousVertex);
      final crossProduct = edge.cross(previousEdge);
      (edge, previousEdge) = (previousEdge, edge);
      previousVertex = vertex;
      // A straight angle counts as both internal and external
      if (crossProduct >= 0) {
        nInteriorAngles++;
      }
      if (crossProduct <= 0) {
        nExteriorAngles++;
      }
    }
    if (nInteriorAngles < nExteriorAngles) {
      _reverseVertices();
      nInteriorAngles = nExteriorAngles;
    }
    _convex = nInteriorAngles == _vertices.length;
  }

  /// Replaces the list of vertices with a reversed copy, since the original
  /// list belongs to the caller.
  void _reverseVertices() {
    _vertices = _vertices.reversed.toList(growable: false);
  }

  @override
  bool get isConvex => _convex;
  late bool _convex;

  @override
  Vector2 get center => _center ??= _calculateCenter();
  Vector2? _center;
  Vector2 _calculateCenter() {
    final center = Vector2.zero();
    _vertices.forEach(center.add);
    return center..scale(1 / _vertices.length);
  }

  @override
  double get perimeter => _perimeter ??= _calculatePerimeter();
  double? _perimeter;
  double _calculatePerimeter() => edges.map((e) => e.length).sum;

  @override
  Aabb2 get aabb => _aabb ??= _calculateAabb();
  Aabb2? _aabb;
  Aabb2 _calculateAabb() {
    final aabb = Aabb2.minMax(_vertices.first, _vertices.first);
    for (final vertex in _vertices) {
      aabb.hullPoint(vertex);
    }
    return aabb;
  }

  @override
  Path asPath() {
    final path = Path()..moveTo(_vertices.last.x, _vertices.last.y);
    for (final vertex in _vertices) {
      path.lineTo(vertex.x, vertex.y);
    }
    return path..close();
  }

  @override
  bool containsPoint(Vector2 point) {
    if (!aabb.intersectsWithVector2(point)) {
      return false;
    }
    final n = _vertices.length;
    if (isConvex) {
      final edges = this.edges;
      // For a convex polygon, a point is inside if for each edge the cross-
      // product of that edge and a vector from the edge's origin to the point
      // is positive or zero.
      for (var i = 0; i < n; i++) {
        if ((point - _vertices[i]).cross(edges[i]) < 0) {
          return false;
        }
      }
      return true;
    } else {
      // For a non-convex polygon, we can verify that a point is inside using
      // the even-odd rule: if a point is inside, then any ray coming out of
      // that point will intersect the polygon an odd number of times. If the
      // point is outside, the number of intersections will be even.
      // In this case we choose a horizontal ray that starts at `point` and
      // goes towards +∞.
      final x0 = point.x;
      final y0 = point.y;
      var intersectionCount = 0;
      var j = n - 1; // index of previous vertex
      for (var i = 0; i < n; i++) {
        final vi = _vertices[i];
        final vj = _vertices[j];
        if (vi.x == x0 && vi.y == y0) {
          return true;
        }
        // A vertex on the ray only counts for the edge that goes below the
        // ray, so that it's counted once when the polygon crosses the ray and
        // zero or two times when it touches the ray and goes back.
        if ((vi.y > y0) != (vj.y > y0)) {
          final dx = (y0 - vj.y) * (vi.x - vj.x) / (vi.y - vj.y) - (x0 - vj.x);
          if (dx == 0) {
            return true;
          } else if (dx > 0) {
            intersectionCount++;
          }
        } else if (vi.y == y0 && vj.y == y0 && (vi.x > x0) != (vj.x > x0)) {
          return true;
        }
        j = i;
      }
      return intersectionCount.isOdd;
    }
  }

  @override
  Shape project(Transform2D transform, [Shape? target]) {
    final n = _vertices.length;
    if (target is Polygon && target.vertices.length == n) {
      for (var i = 0; i < n; i++) {
        target._vertices[i].setFrom(transform.localToGlobal(_vertices[i]));
      }
      target._convex = _convex;
      if (transform.hasReflection) {
        target._reverseVertices();
      }
      target._edges = null;
      target._aabb = null;
      target._center = null;
      target._perimeter = null;
      return target;
    }
    final newVertices = _vertices
        .map((vertex) => transform.localToGlobal(vertex))
        .toList(growable: false);
    final convex = transform.hasReflection ? null : _convex;
    return Polygon(newVertices, convex: convex);
  }

  @override
  void move(Vector2 offset) {
    _vertices.forEach((vertex) => vertex.add(offset));
    _center?.add(offset);
    _aabb?.min.add(offset);
    _aabb?.max.add(offset);
  }

  @override
  Vector2 support(Vector2 direction) {
    var bestVertex = _vertices.first;
    var bestProduct = bestVertex.dot(direction);
    for (final vertex in _vertices) {
      final dotProduct = vertex.dot(direction);
      if (dotProduct > bestProduct) {
        bestProduct = dotProduct;
        bestVertex = vertex;
      }
    }
    return bestVertex;
  }

  static final Vector2 _tmpResult = Vector2.zero();

  @override
  Vector2 nearestPoint(Vector2 point) {
    final edges = this.edges;
    var shortestDistance2 = double.infinity;
    for (var i = 0; i < _vertices.length; i++) {
      final vertex = _vertices[i];
      final edge = edges[i];
      final dotProduct =
          (point.x - vertex.x) * edge.x + (point.y - vertex.y) * edge.y;
      final t = (dotProduct / edge.length2).clamp(-1.0, 0.0);
      final edgePointX = vertex.x + edge.x * t;
      final edgePointY = vertex.y + edge.y * t;
      final dx = edgePointX - point.x;
      final dy = edgePointY - point.y;
      final distance2 = dx * dx + dy * dy;
      if (distance2 < shortestDistance2) {
        shortestDistance2 = distance2;
        _tmpResult.setValues(edgePointX, edgePointY);
      }
    }
    return _tmpResult;
  }

  @override
  String toString() => 'Polygon($vertices)';

  @override
  Vector2 randomPoint({Random? random, bool within = true}) {
    final randomGenerator = random ?? randomFallback;
    if (within) {
      final result = Vector2.zero();
      final min = aabb.min;
      final max = aabb.max;

      while (true) {
        final randomX = min.x + randomGenerator.nextDouble() * (max.x - min.x);
        final randomY = min.y + randomGenerator.nextDouble() * (max.y - min.y);
        result.setValues(randomX, randomY);

        if (containsPoint(result)) {
          return result;
        }
      }
    } else {
      return Polygon.randomPointAlongEdges(_vertices, random: randomGenerator);
    }
  }

  /// Returns a random point on the [vertices].
  static Vector2 randomPointAlongEdges(
    List<Vector2> vertices, {
    Random? random,
  }) {
    final randomGenerator = random ?? randomFallback;
    final verticesLengths = <double>[];
    var totalLength = 0.0;
    for (final (i, startPoint) in vertices.indexed) {
      final endPoint = vertices[(i + 1) % vertices.length];
      final length = startPoint.distanceTo(endPoint);
      verticesLengths.add(length);
      totalLength += length;
    }
    final pointOnEdges = randomGenerator.nextDouble() * totalLength;
    var vertexIndex = 0;
    var currentEndPoint = 0.0;
    late final double localEdgePoint;
    while (vertexIndex < verticesLengths.length) {
      final lastEndPoint = currentEndPoint;
      currentEndPoint += verticesLengths[vertexIndex];
      if (currentEndPoint >= pointOnEdges) {
        localEdgePoint = pointOnEdges - lastEndPoint;
        break;
      }
      vertexIndex++;
    }
    final startPoint = vertices[vertexIndex];
    final endPoint = vertices[(vertexIndex + 1) % vertices.length];
    tmpVector2
      ..setFrom(endPoint)
      ..sub(startPoint)
      ..scaleTo(localEdgePoint);
    return startPoint + tmpVector2;
  }
}
