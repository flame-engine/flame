import 'dart:collection' show UnmodifiableListView;
import 'dart:math' show max, min;

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/extensions.dart';
import 'package:flame/game.dart' show NotifyingVector2;
import 'package:flame/geometry.dart';
import 'package:flame_vector_rasterizer/src/rasterizer_svg.dart';
import 'package:flame_vector_rasterizer/src/rasterizer_svg_component.dart';
import 'package:flutter/foundation.dart' show protected;
import 'package:vector_rasterizer/vector_rasterizer.dart';

/// A Flame [PathHitbox] in the shape of an SVG's paths, made from an
/// [outline] such as [RasterizerSvg.outline].
///
/// Add it to a component such as a [RasterizerSvgComponent]. The hitbox
/// stretches the outline's rect to the parent's size, the way the component
/// draws the SVG, and stretches it again whenever that size changes.
///
/// ```dart
/// final coin = await RasterizerSvg.load('assets/coin.svg');
/// final size = Vector2.all(64);
/// world.add(
///   RasterizerSvgComponent(svg: coin, size: size)
///     ..add(SvgHitbox(coin.outline, size: size)),
/// );
/// ```
///
/// The hitbox's polygons come from the outline's closed contours (see
/// [PathComponent.new]). The outline closes the contours of filled paths, as
/// SVG does when it fills them. The closed contours of paths that are only
/// stroked collide along the middle of the stroke, and their open contours
/// don't collide at all. Holes, such as a ring's or those of an even-odd
/// fill, collide as if filled.
///
/// Making the polygons is most of what a hitbox costs. So hitboxes that
/// sample one outline the same way, such as for the same size, share their
/// polygons. They keep the polygons of the last 8 ways the outline was
/// sampled. Once the outline has hitboxes, don't change its path or the
/// vertices of their polygons.
///
/// Its [aabb], which collision detection computes again in each frame where
/// the hitbox moves, is the box around its polygons' bounds. To compute it,
/// the hitbox composes its own and its ancestors' transforms once, and
/// transforms only the bounds' 4 corners. [PathHitbox] transforms all the
/// polygons' vertices instead. The box is just as tight, except while the
/// hitbox is rotated by an angle that isn't a multiple of 90 degrees. The
/// hitbox transforms its polygons only when they're needed: when its box
/// overlaps another hitbox's, and for hit tests and rays.
///
/// So, compared with a [PathHitbox] given the same polygons, it's made and
/// moved several times faster, and it takes a fraction of the memory until
/// it first collides.
class SvgHitbox(
  /// The SVG outline that the hitbox is made from.
  final SvgOutline outline, {
  Vector2? size,
  double sampling = 1,
  double? tolerance,
  super.filter,
  super.isSolid,
  super.collisionType,
}) extends PathHitbox {
  /// Creates a hitbox from [outline], for a parent of [size].
  ///
  /// It samples the polygons every [sampling] and simplifies them within
  /// [tolerance], which defaults to half the sampling. Both are in the units
  /// of [size], which defaults to the size of the outline's rect. So pass the
  /// parent's size: without it, the polygons are too coarse for an SVG drawn
  /// larger than its rect. See [PathComponent.new] for these and for
  /// [filter].
  this
    : super(
        // PathComponent samples its path in its constructor. An empty path
        // makes that free, and the constructor body takes the shared
        // polygons instead.
        path: Path(),
        sampling: sampling / _units(outline, size),
        tolerance: tolerance == null ? null : tolerance / _units(outline, size),
      ) {
    final shared = _Shared.of(outline);
    _path = shared.path;
    _polygons = shared.sampled(this.sampling, this.tolerance, filter: filter);
    // PathComponent sized the hitbox to its empty path.
    final bounds = outline.path.getBounds();
    this.size.setValues(bounds.width, bounds.height);
  }

  /// Returns the parent units per SVG unit for [size]: the larger of its two
  /// scales, so that the polygons aren't sampled more coarsely than asked in
  /// either direction.
  static double _units(SvgOutline outline, Vector2? size) {
    final rect = outline.rect;
    if (size == null || rect.isEmpty) {
      return 1;
    }
    final units = max(size.x / rect.width, size.y / rect.height);
    return units > 0 && units.isFinite ? units : 1;
  }

  /// The outline's path moved to the origin, as [PathComponent.path] is, and
  /// shared with the outline's other hitboxes.
  @override
  Path get path => _path ?? super.path;

  // Null while PathComponent's constructor reads [path] to sample it.
  Path? _path;

  // The size of the parent, when it's a PositionComponent, which the hitbox
  // listens to while it's mounted. A size changed in place, as a SizeEffect
  // changes it, doesn't call onParentResize.
  NotifyingVector2? _parentSize;

  void _placeAtParentSize() => place(_parentSize!);

  @override
  void onParentResize(Vector2 maxSize) {
    super.onParentResize(maxSize);
    // The listener has already placed it for a PositionComponent's size.
    if (_parentSize == null) {
      place(maxSize);
    }
  }

  @override
  void onMount() {
    super.onMount();
    final parent = this.parent;
    if (parent is PositionComponent) {
      _parentSize = parent.size..addListener(_placeAtParentSize);
    }
  }

  @override
  void onRemove() {
    _parentSize?.removeListener(_placeAtParentSize);
    _parentSize = null;
    super.onRemove();
  }

  /// Stretches the outline's rect to [size], as [RasterizerSvgComponent] draws
  /// its SVG.
  ///
  /// The hitbox calls it with its parent's size when it's mounted, and
  /// whenever that size changes. The polygons keep the sampling they were
  /// made with.
  void place(Vector2 size) {
    final rect = outline.rect;
    if (rect.isEmpty) {
      return;
    }
    final sx = size.x / rect.width;
    final sy = size.y / rect.height;
    // The polygons are relative to the top left of the path's bounds.
    final bounds = outline.path.getBounds();
    position.setValues(
      (bounds.left - rect.left) * sx,
      (bounds.top - rect.top) * sy,
    );
    scale.setValues(sx, sy);
  }

  // PathComponent keeps its polygons, and what it derives from them, private.
  // So the members below copy PathComponent's members that read them, except
  // that they read the shared polygons. PathComponent's other members reach
  // the polygons through these. Passing the shared polygons to PathHitbox
  // instead would copy them for each hitbox (see the class's documentation).

  late final _Polygons _polygons;

  // Its polygons' vertices and edges in the game's coordinates, updated in
  // place as it moves.
  late final _globalPolygons = [
    for (final polygon in _polygons.vertices)
      List.generate(polygon.length, (_) => Vector2.zero(), growable: false),
  ];
  late final _lineSegments = [
    for (final polygon in _polygons.vertices)
      List.generate(polygon.length, (_) => LineSegment.zero(), growable: false),
  ];
  // The map from its local coordinates to the game's, and whether
  // _globalPolygons were made with it.
  final _absoluteTransform = _AbsoluteTransform();
  var _hasValidGlobalPolygons = false;

  void _updateAbsoluteTransform() {
    if (_absoluteTransform.update(this)) {
      _hasValidGlobalPolygons = false;
    }
  }

  @override
  UnmodifiableListView<UnmodifiableListView<Vector2>> get polygons =>
      _polygons.view;

  @override
  @protected
  Path get polygonsPath => _polygons.path;

  @override
  List<List<Vector2>> globalPolygons() {
    // Keyed on the composed transform, as PolygonComponent.globalVertices is:
    // PathComponent's key of absolute position, scale and angle misses
    // rotations on both sides of a non-uniform scale that cancel out.
    _updateAbsoluteTransform();
    if (!_hasValidGlobalPolygons) {
      final transform = _absoluteTransform;
      final polygons = _polygons.vertices;
      for (var i = 0; i < polygons.length; i++) {
        final polygon = polygons[i];
        final globalPolygon = _globalPolygons[i];
        for (var j = 0; j < polygon.length; j++) {
          transform.apply(polygon[j], output: globalPolygon[j]);
        }
        if (transform.isMirrored) {
          // A mirroring transform makes the vertices go clockwise.
          // Reversing them restores the counterclockwise order.
          globalPolygon.reverse();
        }
      }
      _hasValidGlobalPolygons = true;
    }
    return _globalPolygons;
  }

  @override
  bool containsLocalPoint(Vector2 point) {
    // As PathComponent checks its own polygons, which are private.
    if (size.x == 0 || size.y == 0) {
      return false;
    }
    for (final polygon in _polygons.vertices) {
      // Flame marks it internal, but it's PathComponent's own check.
      // ignore: invalid_use_of_internal_member
      if (PolygonComponent.polygonContainsPoint(point, polygon)) {
        return true;
      }
    }
    return false;
  }

  @override
  List<LineSegment> possibleIntersectionVertices(Rect? rect) {
    final rectIntersections = <LineSegment>[];
    if ((rect?.width == 0) ||
        (rect?.height == 0) ||
        width == 0 ||
        height == 0) {
      return rectIntersections;
    }
    final polygons = globalPolygons();
    for (var i = 0; i < polygons.length; i++) {
      final vertices = polygons[i];
      final lineSegments = _lineSegments[i];
      for (var j = 0; j < vertices.length; j++) {
        final edge = lineSegments[j]
          ..from.setFrom(vertices[j])
          ..to.setFrom(vertices[(j + 1) % vertices.length]);
        if (rect?.intersectsSegment(edge.from, edge.to) ?? true) {
          rectIntersections.add(edge);
        }
      }
    }
    return rectIntersections;
  }

  @override
  void renderDebugMode(Canvas canvas) {
    // PathComponent's version draws its own polygons' path, which is empty
    // here.
    super.renderDebugMode(canvas);
    canvas.drawPath(polygonsPath, debugPaint);
  }

  /// Sets [aabb] to the box around its polygons' bounds, as the class
  /// describes.
  @override
  void computeAabb(Aabb2 aabb) {
    final bounds = _polygons.bounds;
    if (bounds == null) {
      super.computeAabb(aabb);
      return;
    }
    // The map from its local coordinates to the game's, as absolutePositionOf
    // maps them, composed once rather than for each corner:
    // x' = a x + c y + tx, y' = b x + d y + ty. Inlined rather than through
    // _AbsoluteTransform.update, which measured slower here.
    var m = transform.transformMatrix.storage;
    var (a, b, c, d, tx, ty) = (m[0], m[1], m[4], m[5], m[12], m[13]);
    for (var ancestor = parent; ancestor != null; ancestor = ancestor.parent) {
      if (ancestor is! PositionComponent) {
        continue;
      }
      m = ancestor.transform.transformMatrix.storage;
      (a, b, c, d, tx, ty) = (
        m[0] * a + m[4] * b,
        m[1] * a + m[5] * b,
        m[0] * c + m[4] * d,
        m[1] * c + m[5] * d,
        m[0] * tx + m[4] * ty + m[12],
        m[1] * tx + m[5] * ty + m[13],
      );
    }
    // The minimum and maximum of each coordinate, as the sums of the minimum
    // and maximum of its terms.
    final (ax0, ax1) = (a * bounds.left, a * bounds.right);
    final (bx0, bx1) = (b * bounds.left, b * bounds.right);
    final (cy0, cy1) = (c * bounds.top, c * bounds.bottom);
    final (dy0, dy1) = (d * bounds.top, d * bounds.bottom);
    aabb.min.setValues(
      _outward(min(ax0, ax1) + min(cy0, cy1) + tx, -1),
      _outward(min(bx0, bx1) + min(dy0, dy1) + ty, -1),
    );
    aabb.max.setValues(
      _outward(max(ax0, ax1) + max(cy0, cy1) + tx, 1),
      _outward(max(bx0, bx1) + max(dy0, dy1) + ty, 1),
    );
  }

  /// Returns [v] moved a few float32 steps in [direction], because points on
  /// a box's edges count as outside it.
  ///
  /// PathHitbox adds 1e-15 for the same reason, but the box's vectors are
  /// float32, which round that away at coordinates past about 1e-8.
  static double _outward(double v, double direction) =>
      v + direction * (v.abs() + 1) * 1e-6;
}

/// The map from a component's local coordinates to the game's, as
/// [PositionComponent.absolutePositionOf] maps them:
/// `(a x + c y + tx, b x + d y + ty)`.
///
/// A copy of Flame's AbsoluteTransform, which Flame keeps internal.
class _AbsoluteTransform() {
  double a = 1;
  double b = 0;
  double c = 0;
  double d = 1;
  double tx = 0;
  double ty = 0;

  /// Whether the map mirrors shapes, which reverses their vertices' order.
  bool get isMirrored => a * d - b * c < 0;

  /// Composes the transforms of [component] and its ancestors, and returns
  /// whether the map changed.
  bool update(PositionComponent component) {
    var m = component.transform.transformMatrix.storage;
    var (a, b, c, d, tx, ty) = (m[0], m[1], m[4], m[5], m[12], m[13]);
    for (var p = component.parent; p != null; p = p.parent) {
      if (p is! PositionComponent) {
        continue;
      }
      m = p.transform.transformMatrix.storage;
      (a, b, c, d, tx, ty) = (
        m[0] * a + m[4] * b,
        m[1] * a + m[5] * b,
        m[0] * c + m[4] * d,
        m[1] * c + m[5] * d,
        m[0] * tx + m[4] * ty + m[12],
        m[1] * tx + m[5] * ty + m[13],
      );
    }
    final changed =
        a != this.a ||
        b != this.b ||
        c != this.c ||
        d != this.d ||
        tx != this.tx ||
        ty != this.ty;
    this.a = a;
    this.b = b;
    this.c = c;
    this.d = d;
    this.tx = tx;
    this.ty = ty;
    return changed;
  }

  /// Maps the local [point] into [output].
  void apply(Vector2 point, {required Vector2 output}) {
    final (x, y) = (point.x, point.y);
    output.setValues(a * x + c * y + tx, b * x + d * y + ty);
  }
}

/// What the hitboxes of an outline share: its path moved to the origin, and
/// its polygons for each of the last few ways it was sampled.
class _Shared(SvgOutline outline) {
  /// What each outline's hitboxes share, kept for as long as the outline
  /// lives.
  static final _all = Expando<_Shared>();

  factory _Shared.of(SvgOutline outline) => _all[outline] ??= _Shared(outline);

  /// How many ways of sampling an outline keep their polygons, so that
  /// hitboxes made for ever-changing sizes don't pile up polygons.
  static const _kept = 8;

  /// The outline's path moved to the origin.
  final Path path = outline.path.toOrigin;

  // Polygons by sampling, tolerance and filter, the most recently used last.
  final _sampled =
      <({double sampling, double? tolerance, bool filter}), _Polygons>{};

  /// Returns the polygons sampled every [sampling], within [tolerance], with
  /// [filter] or not (see [PathComponent.new]).
  ///
  /// It makes them as PathComponent does, or returns the ones made earlier
  /// for the same values.
  _Polygons sampled(
    double sampling,
    double? tolerance, {
    required bool filter,
  }) {
    final key = (sampling: sampling, tolerance: tolerance, filter: filter);
    final kept = _sampled.remove(key);
    if (kept != null) {
      return _sampled[key] = kept;
    }
    if (_sampled.length == _kept) {
      _sampled.remove(_sampled.keys.first);
    }
    return _sampled[key] = _Polygons(
      path.toPolygons(sampling: sampling, tolerance: tolerance, filter: filter),
    );
  }
}

/// An outline's polygons sampled one way, and what its hitboxes derive from
/// them.
class _Polygons(
  /// The vertices of each polygon, in its hitboxes' coordinates.
  final List<List<Vector2>> vertices,
) {
  /// The [vertices], as [PathComponent.polygons].
  late final view = UnmodifiableListView([
    for (final polygon in vertices) UnmodifiableListView(polygon),
  ]);

  /// The polygons as one path, as in PathComponent.
  late final Path path = _pathOf(vertices);

  /// Their bounds, or null without polygons.
  late final Rect? bounds = _boundsOf(vertices);

  static Path _pathOf(List<List<Vector2>> polygons) {
    final path = Path();
    for (final polygon in polygons) {
      path.addPolygon(
        polygon.map((vertex) => vertex.toOffset()).toList(growable: false),
        true,
      );
    }
    return path;
  }

  static Rect? _boundsOf(Iterable<Iterable<Vector2>> polygons) {
    final vertices = polygons.expand((polygon) => polygon);
    if (vertices.isEmpty) {
      return null;
    }
    var (left, top) = (double.infinity, double.infinity);
    var (right, bottom) = (double.negativeInfinity, double.negativeInfinity);
    for (final vertex in vertices) {
      left = min(left, vertex.x);
      top = min(top, vertex.y);
      right = max(right, vertex.x);
      bottom = max(bottom, vertex.y);
    }
    return Rect.fromLTRB(left, top, right, bottom);
  }
}
