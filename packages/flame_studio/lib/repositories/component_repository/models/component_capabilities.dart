import 'package:flame_studio/repositories/repositories.dart';

/// A [ComponentData] that has a [ComponentPosition].
///
/// Implemented by every component type backed by a Flame
/// `PositionComponent`. The position is only edited on child components:
/// the root is placed by whoever uses it.
abstract interface class PositionedComponent() {
  /// Creates a [PositionedComponent].
  this;

  /// The position of the component, relative to its parent.
  ComponentPosition get position;

  /// Returns a copy of this component with [position] replaced.
  ComponentData copyWithPosition(ComponentPosition position);
}

/// A [ComponentData] that has a [ComponentAnchor].
///
/// Implemented by every component type backed by a Flame
/// `PositionComponent`. Like the position, the anchor is only edited on
/// child components: the root is placed by whoever uses it.
abstract interface class AnchoredComponent() {
  /// Creates an [AnchoredComponent].
  this;

  /// The point of the component that is placed at its position.
  ComponentAnchor get anchor;

  /// Returns a copy of this component with [anchor] replaced.
  ComponentData copyWithAnchor(ComponentAnchor anchor);
}

/// A [ComponentData] that has a [ComponentAngle].
///
/// Implemented by every component type backed by a Flame
/// `PositionComponent`. Like the position, the angle is only edited on
/// child components: the root is placed by whoever uses it.
abstract interface class RotatedComponent() {
  /// Creates a [RotatedComponent].
  this;

  /// The rotation of the component around its anchor.
  ComponentAngle get angle;

  /// Returns a copy of this component with [angle] replaced.
  ComponentData copyWithAngle(ComponentAngle angle);
}

/// A [ComponentData] that has a [ComponentSize].
///
/// Implemented by every component type backed by a Flame
/// `PositionComponent`.
abstract interface class SizedComponent() {
  /// Creates a [SizedComponent].
  this;

  /// The size of the component.
  ComponentSize get size;

  /// Returns a copy of this component with [size] replaced.
  ComponentData copyWithSize(ComponentSize size);
}

/// A [ComponentData] that draws with a [ComponentPaint].
abstract interface class PaintedComponent() {
  /// Creates a [PaintedComponent].
  this;

  /// The paint of the component.
  ComponentPaint get paint;

  /// Returns a copy of this component with [paint] replaced.
  ComponentData copyWithPaint(ComponentPaint paint);
}

/// A [ComponentData] that has a [ComponentRadius].
///
/// Implemented by round component types, such as circles, whose Flame size
/// is derived from the radius.
abstract interface class RadiusComponent() {
  /// Creates a [RadiusComponent].
  this;

  /// The radius of the component.
  ComponentRadius get radius;

  /// Returns a copy of this component with [radius] replaced.
  ComponentData copyWithRadius(ComponentRadius radius);
}

/// A [ComponentData] that has a [ComponentCornerRadius].
///
/// Implemented by rectangular component types that can have rounded
/// corners. Flame has no rounded rectangle component, so the preview and
/// the generated code draw them themselves.
abstract interface class RoundedComponent() {
  /// Creates a [RoundedComponent].
  this;

  /// The radius of the corners of the component.
  ComponentCornerRadius get cornerRadius;

  /// Returns a copy of this component with [cornerRadius] replaced.
  ComponentData copyWithCornerRadius(ComponentCornerRadius cornerRadius);
}

/// A [ComponentData] that has [ComponentVertices].
///
/// Implemented by polygon component types, whose Flame size is the
/// bounding box of the vertices.
abstract interface class VerticesComponent() {
  /// Creates a [VerticesComponent].
  this;

  /// The vertices of the component.
  ComponentVertices get vertices;

  /// Returns a copy of this component with [vertices] replaced.
  ComponentData copyWithVertices(ComponentVertices vertices);
}

/// A [ComponentData] that draws a [ComponentSprite].
abstract interface class SpriteBackedComponent() {
  /// Creates a [SpriteBackedComponent].
  this;

  /// The sprite of the component.
  ComponentSprite get sprite;

  /// Returns a copy of this component with [sprite] replaced.
  ComponentData copyWithSprite(ComponentSprite sprite);
}

/// A [ComponentData] that is a Flame hitbox, with a [ComponentCollision].
///
/// Hitboxes are only children, and have no children of their own: Flame
/// requires a hitbox to be inside a `PositionComponent`.
abstract interface class HitboxComponent() {
  /// Creates a [HitboxComponent].
  this;

  /// How the hitbox collides with others.
  ComponentCollision get collision;

  /// Returns a copy of this component with [collision] replaced.
  ComponentData copyWithCollision(ComponentCollision collision);
}
