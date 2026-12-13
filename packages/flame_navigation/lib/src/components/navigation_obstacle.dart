import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/extensions.dart';
import 'package:flame_navigation/src/bake/covering_circle.dart';
import 'package:flame_navigation/src/bake/navigation_shape.dart';
import 'package:flame_navigation/src/components/navigation_region.dart';
import 'package:flame_navigation/src/core/navigation_area.dart';
import 'package:flutter/foundation.dart';

enum _ObstacleKind() {
  rectangle,
  polygon,
  circle,
}

/// An obstacle, or an [area], that is baked into a [NavigationRegion] while it
/// is mounted, like a crate that can be pushed around or a door that opens
/// and closes.
///
/// When it is added or removed, the part of the region that it covers is
/// baked again, and so is it when it moves while [carve] is true, so agents
/// find their way around it wherever it is.
///
/// The obstacle belongs to the given [region], otherwise to the one that
/// [NavigationRegion.of] finds where it is, which it finds again when it
/// moves out of it.
class NavigationObstacle extends PositionComponent {
  /// Creates an obstacle that covers the rectangle of its [size].
  NavigationObstacle.rectangle({
    super.position,
    super.size,
    super.scale,
    super.angle,
    super.anchor,
    super.children,
    super.priority,
    super.key,
    this.area = NavigationArea.blocked,
    this.carve = true,
    this.region,
  }) : _kind = _ObstacleKind.rectangle,
       _vertices = const [];

  /// Creates an obstacle in the form of a polygon with the given [vertices],
  /// relative to the top-left corner of the component.
  NavigationObstacle.polygon(
    List<Vector2> vertices, {
    super.position,
    super.scale,
    super.angle,
    super.anchor,
    super.children,
    super.priority,
    super.key,
    this.area = NavigationArea.blocked,
    this.carve = true,
    this.region,
  }) : assert(vertices.length >= 3, 'A polygon needs at least 3 vertices'),
       _kind = _ObstacleKind.polygon,
       _vertices = [for (final vertex in vertices) vertex.clone()],
       super(size: _boundsSize(vertices));

  /// Creates an obstacle in the form of a circle with the given [radius],
  /// that fills the size of the component.
  NavigationObstacle.circle({
    required double radius,
    super.position,
    super.scale,
    super.angle,
    super.anchor,
    super.children,
    super.priority,
    super.key,
    this.area = NavigationArea.blocked,
    this.carve = true,
    this.region,
  }) : _kind = _ObstacleKind.circle,
       _vertices = const [],
       super(size: Vector2.all(radius * 2));

  static Vector2 _boundsSize(List<Vector2> vertices) {
    var width = 0.0;
    var height = 0.0;
    for (final vertex in vertices) {
      width = max(width, vertex.x);
      height = max(height, vertex.y);
    }
    return Vector2(width, height);
  }

  final _ObstacleKind _kind;
  final List<Vector2> _vertices;

  /// The area that the obstacle is baked as, see [NavigationArea].
  final int area;

  /// Whether the obstacle is baked again where it moves to when it moves.
  ///
  /// When false, the obstacle is baked where it is when it is added, and
  /// stays there in the grid until it is removed, wherever it moves to.
  bool carve;

  /// The region that the obstacle belongs to, or null to find it by itself.
  NavigationRegion? region;

  NavigationRegion? _registeredRegion;
  List<NavigationShape> _bakedShapes = const [];
  Rect _bakedBounds = Rect.zero;

  /// Where the origin and the two axes of the obstacle were in the world,
  /// and its size, when it was last baked. They tell whether the obstacle
  /// moved, turned, was scaled or flipped, or changed size since.
  final Vector2 _bakedOrigin = Vector2.zero();
  final Vector2 _bakedAxisX = Vector2.zero();
  final Vector2 _bakedAxisY = Vector2.zero();
  final Vector2 _bakedSize = Vector2.zero();
  static final Vector2 _unitX = Vector2(1, 0);
  static final Vector2 _unitY = Vector2(0, 1);

  /// The shapes in world coordinates that the obstacle was last baked as,
  /// which are the ones that its region bakes.
  List<NavigationShape> get bakedShapes => _bakedShapes;

  /// The bounds of the obstacle in the world when it was last baked.
  Rect get bakedBounds => _bakedBounds;

  /// The shapes in world coordinates that cover the obstacle where it is now.
  List<NavigationShape> shapes() {
    switch (_kind) {
      case _ObstacleKind.circle:
        // A circle that is scaled more along one axis is an ellipse, which
        // the circle around its longest axis covers.
        return [coveringCircle(this, area)];
      case _ObstacleKind.rectangle:
        return [
          NavigationPolygon([
            absolutePositionOf(Vector2.zero()),
            absolutePositionOf(Vector2(size.x, 0)),
            absolutePositionOf(size),
            absolutePositionOf(Vector2(0, size.y)),
          ], area: area),
        ];
      case _ObstacleKind.polygon:
        return [
          NavigationPolygon([
            for (final vertex in _vertices) absolutePositionOf(vertex),
          ], area: area),
        ];
    }
  }

  /// Remembers where the obstacle is now, as what its region bakes.
  void _snapshot() {
    _bakedShapes = shapes();
    _bakedBounds = _bakedShapes
        .map((shape) => shape.bounds)
        .reduce((a, b) => a.expandToInclude(b));
    _bakedOrigin.setFrom(absolutePositionOf(Vector2.zero()));
    _bakedAxisX.setFrom(absolutePositionOf(_unitX));
    _bakedAxisY.setFrom(absolutePositionOf(_unitY));
    _bakedSize.setFrom(size);
  }

  /// Whether the obstacle is not where it was last baked anymore.
  ///
  /// Three points of the obstacle tell where all of it is, so this is
  /// cheaper than finding its shapes again.
  bool _hasChanged() =>
      size != _bakedSize ||
      absolutePositionOf(Vector2.zero()) != _bakedOrigin ||
      absolutePositionOf(_unitX) != _bakedAxisX ||
      absolutePositionOf(_unitY) != _bakedAxisY;

  @override
  @mustCallSuper
  void onMount() {
    super.onMount();
    _register();
  }

  void _register() {
    final region =
        this.region ?? NavigationRegion.of(this, position: absolutePosition);
    if (region == null) {
      return;
    }
    _snapshot();
    _registeredRegion = region;
    region.addObstacle(this);
  }

  @override
  @mustCallSuper
  void update(double dt) {
    super.update(dt);
    final region = _registeredRegion;
    if (region == null || !region.isMounted) {
      // The region may have been added after the obstacle, or removed.
      _registeredRegion = null;
      _register();
      return;
    }
    if (!carve || !_hasChanged()) {
      return;
    }
    if (this.region == null &&
        !region.bounds.contains(absoluteCenter.toOffset())) {
      // It moved out of its region, maybe into another one.
      final next = NavigationRegion.of(this, position: absoluteCenter);
      if (next != null && next != region) {
        region.removeObstacle(this);
        _registeredRegion = null;
        _register();
        return;
      }
    }
    final before = _bakedBounds;
    _snapshot();
    region.moveObstacle(this, before);
  }

  @override
  @mustCallSuper
  void onRemove() {
    _registeredRegion?.removeObstacle(this);
    _registeredRegion = null;
    super.onRemove();
  }

  @override
  void renderDebugMode(Canvas canvas) {
    super.renderDebugMode(canvas);
    switch (_kind) {
      case _ObstacleKind.circle:
        canvas.drawCircle((size / 2).toOffset(), size.x / 2, debugPaint);
      case _ObstacleKind.rectangle:
        break;
      case _ObstacleKind.polygon:
        canvas.drawPath(
          Path()..addPolygon(
            [for (final vertex in _vertices) vertex.toOffset()],
            true,
          ),
          debugPaint,
        );
    }
  }
}
