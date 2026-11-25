import 'dart:math';

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/extensions.dart';
import 'package:flame_navigation/src/bake/navigation_shape.dart';
import 'package:flame_navigation/src/bake/navigation_source.dart';
import 'package:flame_navigation/src/components/navigation_agent.dart';
import 'package:flame_navigation/src/core/navigation_area.dart';

/// A [NavigationSource] that bakes the hitboxes of the components under the
/// [root] component as obstacles, or as the given [area].
///
/// The hitboxes of a [ScreenHitbox] and of the components that have a
/// [NavigationAgent] are left out, since they are the edges of the screen or
/// characters that move around rather than something in the way, as well as
/// the hitboxes that the [filter] rejects.
///
/// The hitboxes are read where they are when the grid is baked, so when they
/// move, the grid has to be baked again. Only the hitboxes that are mounted
/// are baked: the ones added since the last update are not in the world yet,
/// and the ones that are being removed, or whose ancestor is, are left out
/// already.
class HitboxNavigationSource(
  /// The component whose descendants' hitboxes are baked, usually the world.
  final Component root, {

  /// Which hitboxes to bake, all of them when null.
  final bool Function(ShapeHitbox hitbox)? filter,

  /// The area that the hitboxes are baked as, see [NavigationArea].
  final int area = NavigationArea.blocked,
}) implements NavigationSource {
  /// Creates a source that bakes the hitboxes under the [root] component.
  this;

  @override
  Iterable<NavigationShape> collect() sync* {
    for (final hitbox in root.descendants().whereType<ShapeHitbox>()) {
      if (!hitbox.isMounted || _isLeftOut(hitbox)) {
        continue;
      }
      if (filter != null && !filter!(hitbox)) {
        continue;
      }
      yield* shapesOf(hitbox, area: area);
    }
  }

  static bool _isLeftOut(ShapeHitbox hitbox) {
    return hitbox
        .ancestors(includeSelf: true)
        .any(
          (component) =>
              component.isRemoving ||
              component is ScreenHitbox ||
              NavigationAgent.of(component) != null,
        );
  }

  /// The shapes in world coordinates that cover the given [hitbox].
  static Iterable<NavigationShape> shapesOf(
    ShapeHitbox hitbox, {
    int area = NavigationArea.blocked,
  }) sync* {
    switch (hitbox) {
      case final CircleComponent circle:
        // A circle that is sized or scaled more along one axis is an
        // ellipse, which the circle around its longest axis covers. The
        // scale is negative when the circle or an ancestor is flipped.
        final size = circle.size;
        final scale = circle.absoluteScale;
        yield NavigationCircle(
          circle.absoluteCenter,
          max(size.x * scale.x.abs(), size.y * scale.y.abs()) / 2,
          area: area,
        );
      case final PolygonComponent polygon:
        yield NavigationPolygon(
          [for (final vertex in polygon.globalVertices()) vertex.clone()],
          area: area,
        );
      case final PathComponent path:
        for (final polygon in path.globalPolygons()) {
          if (polygon.length >= 3) {
            yield NavigationPolygon(
              [for (final vertex in polygon) vertex.clone()],
              area: area,
            );
          }
        }
      default:
        final aabb = hitbox.aabb;
        yield NavigationPolygon.rect(
          Rect.fromLTRB(aabb.min.x, aabb.min.y, aabb.max.x, aabb.max.y),
          area: area,
        );
    }
  }
}
