import 'package:flame_navigation/src/bake/navigation_shape.dart';

/// Something that tells a navigation grid where the obstacles and the areas
/// of the world are when it is baked, like the hitboxes of the game, a Tiled
/// map or shapes made by hand.
abstract interface class NavigationSource() {
  /// Creates a source.
  this;

  /// The shapes to bake, in world coordinates.
  ///
  /// It is called each time that the grid is baked, so the shapes can change
  /// between bakes.
  Iterable<NavigationShape> collect();
}
