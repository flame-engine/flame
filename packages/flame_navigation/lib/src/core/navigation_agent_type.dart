import 'package:flame_navigation/src/core/navigation_area.dart';

/// A kind of agent that walks over a navigation grid.
///
/// Agents of different sizes can share the same baked grid: the grid keeps how
/// far each cell is from the closest obstacle, so a big agent only goes where
/// it fits, while a small one can go through narrow gaps.
class const NavigationAgentType({
  /// The radius of the agent, in world units.
  final double radius = 0,

  /// The areas that the agent can walk over, where the bit `1 << id` stands
  /// for the area with that id, see [NavigationArea.maskOf].
  final int areaMask = NavigationArea.allAreas,

  /// An optional name for the agent type, used when debugging.
  final String? name,
}) {
  /// Creates a kind of agent with the given [radius] and [areaMask].
  this;

  /// A point-sized agent that can walk over every area.
  static const NavigationAgentType point = NavigationAgentType();

  /// Whether this agent type can walk over the given [area].
  bool canWalkOn(int area) =>
      NavigationArea.isWalkable(area) && (areaMask & (1 << area)) != 0;

  @override
  String toString() {
    final prefix = name == null ? '' : '$name, ';
    return 'NavigationAgentType(${prefix}radius: $radius)';
  }
}
