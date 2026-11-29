import 'package:flame_navigation/src/core/navigation_agent_type.dart';

/// The ids of the areas that the cells of a navigation grid belong to.
///
/// An area tells how costly it is to walk over a cell, like a road that is
/// cheap or a swamp that is expensive to cross, and agents can be kept out of
/// some of them through their [NavigationAgentType.areaMask]. There are
/// [NavigationArea.count] walkable areas, with ids from 0 to
/// `NavigationArea.count - 1`, and one more for the cells that nothing can walk
/// over, [NavigationArea.blocked].
///
/// The cost of each area is set when baking, see `NavigationBaker.bakeGrid`.
abstract final class NavigationArea() {
  /// The areas are constants, so this class is never created.
  this;

  /// The area of the cells that no shape covers.
  static const int walkable = 0;

  /// The area of the cells that no agent can walk over.
  static const int blocked = 255;

  /// The number of walkable areas.
  static const int count = 32;

  /// The mask that contains all the walkable areas.
  static const int allAreas = 0xFFFFFFFF;

  /// Whether [area] is the id of a walkable area.
  static bool isWalkable(int area) => area >= 0 && area < count;

  /// The mask that contains only the given [areas], see
  /// [NavigationAgentType.areaMask].
  static int maskOf(Iterable<int> areas) {
    var mask = 0;
    for (final area in areas) {
      assert(isWalkable(area), 'Not a walkable area: $area');
      mask |= 1 << area;
    }
    return mask;
  }
}
