import 'package:flame_navigation/src/bake/navigation_shape.dart';
import 'package:flame_navigation/src/bake/navigation_source.dart';

/// A [NavigationSource] with a list of [shapes] that are made by hand.
///
/// The [shapes] can be changed, and the changes are taken into account the
/// next time that the grid is baked.
class ShapesNavigationSource([Iterable<NavigationShape> shapes = const []])
    implements NavigationSource {
  /// Creates a source that bakes the given [shapes].
  this;

  /// The shapes to bake.
  final List<NavigationShape> shapes = [...shapes];

  @override
  Iterable<NavigationShape> collect() => shapes;
}
