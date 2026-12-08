import 'dart:ui' as ui;

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame_studio/component_editor/widgets/preview/preview_hitboxes.dart';
import 'package:flame_studio/component_editor/widgets/preview/preview_position_component.dart';
import 'package:flame_studio/component_editor/widgets/preview/preview_rectangle_component.dart';
import 'package:flame_studio/component_editor/widgets/preview/preview_sprite_component.dart';
import 'package:flame_studio/repositories/repositories.dart';
import 'package:flutter/painting.dart';

/// Builds the Flame component that previews the root [component], with its
/// children.
///
/// The root is anchored at its center, at the origin of the world, so it
/// is centered on screen; its stored position is ignored because the root
/// is placed by whoever uses it, and it is not rotated for the same reason.
/// Children use their own anchor (Flame's default top left one unless
/// edited) and angle, and are positioned relative to their parent, like in
/// the generated code.
///
/// Sprites draw the [images] of their image, by asset path.
PositionComponent buildFlameComponent(
  ComponentData component, {
  Map<String, ui.Image> images = const {},
}) {
  return _placeRoot(_build(component, images));
}

PositionComponent _placeRoot(PositionComponent root) {
  root
    ..anchor = Anchor.center
    ..angle = 0
    ..position.setZero();
  return root;
}

PositionComponent _build(
  ComponentData component,
  Map<String, ui.Image> images,
) {
  final target = switch (component) {
    // Flame's RectangleComponent can't round its corners.
    RectangleComponentData() => PreviewRectangleComponent(),
    CircleComponentData() => CircleComponent(),
    PolygonComponentData(:final vertices) => PolygonComponent(
      _vectors(vertices),
    ),
    // Flame's SpriteComponent can't be mounted without a sprite.
    SpriteComponentData() => PreviewSpriteComponent(),
    // Outlined, since a plain PositionComponent would be invisible.
    PositionComponentData() => PreviewPositionComponent(),
    // Hitboxes draw nothing either, so they are outlined too.
    RectangleHitboxData() => PreviewRectangleHitbox(),
    CircleHitboxData() => PreviewCircleHitbox(),
    PolygonHitboxData(:final vertices) => PreviewPolygonHitbox(
      _vectors(vertices),
    ),
  };
  applyProperties(target, component, images: images);
  // Children added before mounting are stored right away, in order.
  for (final child in component.children) {
    target.add(_build(child, images));
  }
  return target;
}

/// A new list of the [vertices], since Flame changes the list it is given.
List<Vector2> _vectors(ComponentVertices vertices) => [
  for (final vertex in vertices.vertices) Vector2(vertex.x, vertex.y),
];

/// Whether [a] and [b] have the same types arranged in the same tree, so
/// that the Flame components built for [a] can be updated to show [b].
///
/// Polygons with different vertices don't have the same shape: a Flame
/// polygon can't change its number of vertices, nor be given new ones from
/// outside.
bool haveSameShape(ComponentData a, ComponentData b) {
  if (a.type != b.type || a.children.length != b.children.length) {
    return false;
  }
  if ((a, b) case (final VerticesComponent a, final VerticesComponent b)
      when a.vertices != b.vertices) {
    return false;
  }
  for (var i = 0; i < a.children.length; i++) {
    if (!haveSameShape(a.children[i], b.children[i])) {
      return false;
    }
  }
  return true;
}

/// Applies the properties of the root [component] and of all of its
/// children to [target] and its children, which must have been built by
/// [buildFlameComponent] for a component of the same shape (see
/// [haveSameShape]).
///
/// Like in [buildFlameComponent], the root stays centered.
void applyTree(
  PositionComponent target,
  ComponentData component, {
  Map<String, ui.Image> images = const {},
}) {
  _placeRoot(_applyNode(target, component, images));
}

PositionComponent _applyNode(
  PositionComponent target,
  ComponentData component,
  Map<String, ui.Image> images,
) {
  applyProperties(target, component, images: images);
  final children = target.children.whereType<PositionComponent>();
  for (final (index, child) in children.indexed) {
    _applyNode(child, component.children[index], images);
  }
  return target;
}

/// The Flame component at [path] in the tree built by
/// [buildFlameComponent] from [root] (see `ComponentTree` for paths).
PositionComponent flameNodeAt(PositionComponent root, List<int> path) {
  var node = root;
  for (final index in path) {
    node = node.children.whereType<PositionComponent>().elementAt(index);
  }
  return node;
}

/// Applies every property [component] has to [target].
///
/// New shared properties should be wired here so that every component type
/// that has them is previewed correctly.
T applyProperties<T extends PositionComponent>(
  T target,
  ComponentData component, {
  Map<String, ui.Image> images = const {},
}) {
  if (component case final PositionedComponent positioned) {
    applyPosition(target, positioned.position);
  }
  if (component case final AnchoredComponent anchored) {
    applyAnchor(target, anchored.anchor);
  }
  if (component case final RotatedComponent rotated) {
    applyAngle(target, rotated.angle);
  }
  if (component case final SizedComponent sized) {
    applySize(target, sized.size);
  }
  if (component case final RadiusComponent round
      when target is CircleComponent) {
    applyRadius(target as CircleComponent, round.radius);
  }
  if (component case final PaintedComponent painted when target is HasPaint) {
    applyPaint(target as HasPaint, painted.paint);
  }
  if (component case final RoundedComponent rounded
      when target is PreviewRectangleComponent) {
    applyCornerRadius(
      target as PreviewRectangleComponent,
      rounded.cornerRadius,
    );
  }
  if (component case final SpriteBackedComponent spriteBacked
      when target is PreviewSpriteComponent) {
    applySprite(target as PreviewSpriteComponent, spriteBacked.sprite, images);
  }
  if (component case final HitboxComponent hitbox when target is ShapeHitbox) {
    applyCollision(target as ShapeHitbox, hitbox.collision);
  }
  return target;
}

/// Applies [position] to [target].
void applyPosition(PositionComponent target, ComponentPosition position) {
  target.position.setValues(position.x, position.y);
}

/// Applies [anchor] to [target].
void applyAnchor(PositionComponent target, ComponentAnchor anchor) {
  target.anchor = Anchor(anchor.x, anchor.y);
}

/// Applies [angle] to [target].
void applyAngle(PositionComponent target, ComponentAngle angle) {
  target.angle = angle.radians;
}

/// Applies [size] to [target].
void applySize(PositionComponent target, ComponentSize size) {
  target.size.setValues(size.width, size.height);
}

/// Applies [radius] to [target], which also sets its size.
void applyRadius(CircleComponent target, ComponentRadius radius) {
  target.radius = radius.radius;
}

/// Applies [paint] to [target].
void applyPaint(HasPaint target, ComponentPaint paint) {
  target.paint
    ..color = Color(paint.color)
    ..style = switch (paint.style) {
      PaintStyle.fill => PaintingStyle.fill,
      PaintStyle.stroke => PaintingStyle.stroke,
    };
}

/// Applies [cornerRadius] to [target].
void applyCornerRadius(
  PreviewRectangleComponent target,
  ComponentCornerRadius cornerRadius,
) {
  target.cornerRadius = cornerRadius.radius;
}

/// Applies [sprite] to [target], which draws nothing while its image is not
/// one of [images].
void applySprite(
  PreviewSpriteComponent target,
  ComponentSprite sprite,
  Map<String, ui.Image> images,
) {
  final image = images[sprite.image];
  target.sprite = image == null
      ? null
      : Sprite(
          image,
          srcPosition: Vector2(sprite.srcPosition.x, sprite.srcPosition.y),
          srcSize: Vector2(sprite.srcSize.width, sprite.srcSize.height),
        );
}

/// Applies [collision] to [target].
void applyCollision(ShapeHitbox target, ComponentCollision collision) {
  target
    ..collisionType = switch (collision.type) {
      HitboxCollisionType.active => CollisionType.active,
      HitboxCollisionType.passive => CollisionType.passive,
      HitboxCollisionType.inactive => CollisionType.inactive,
    }
    ..isSolid = collision.isSolid;
}
