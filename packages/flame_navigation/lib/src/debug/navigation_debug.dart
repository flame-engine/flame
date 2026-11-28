import 'dart:math';
import 'dart:ui';

import 'package:flame_navigation/src/core/navigation_agent_type.dart';
import 'package:flame_navigation/src/core/navigation_area.dart';
import 'package:flame_navigation/src/core/navigation_grid.dart';

/// What the debug views of the navigation draw, see [NavigationDebug].
enum NavigationDebugFlag() {
  /// The outline of the area that the navigation grid covers.
  bounds,

  /// The lines between the cells of the grid.
  grid,

  /// The cells that are blocked.
  blocked,

  /// The cells of each area other than [NavigationArea.walkable], in a color
  /// for each area, see [NavigationDebug.areaColor].
  areas,

  /// How far each cell is from the closest obstacle, as a heat map, or the
  /// cells where an agent of [NavigationDebug.clearanceAgentType] does not
  /// fit when it is set.
  clearance,

  /// The outlines of the shapes that were baked into the grid, to compare
  /// them with the hitboxes or the map that they come from.
  sources,

  /// The parts of the grid that were baked again, see
  /// `NavigationRegion.markDirty`, which flash for a moment.
  dirtyRegions,

  /// The cells that the last path search of the region looked at, see
  /// [NavigationDebug.closedColor] and [NavigationDebug.openColor].
  searchExplored,

  /// The path of each agent, with its waypoints.
  path,

  /// Where each agent is going.
  target,

  /// The radius of each agent.
  radius,

  /// The velocity that each agent wants to move with.
  desiredVelocity,
}

/// How the navigation is drawn when debugging, which is when `debugMode` is
/// true on a `NavigationRegion` or a `NavigationAgent`, in the same way as for
/// hitboxes.
///
/// The [flags] choose what is drawn, and can be changed at any time.
class NavigationDebug({
  Set<NavigationDebugFlag> flags = defaultFlags,

  /// The agent type whose clearance is shown by
  /// [NavigationDebugFlag.clearance], or null to show the clearance of each
  /// cell as a heat map.
  var NavigationAgentType? clearanceAgentType,

  /// The color of [NavigationDebugFlag.bounds] and [NavigationDebugFlag.grid].
  var Color gridColor = const Color(0x66FFFFFF),

  /// The color of [NavigationDebugFlag.blocked].
  var Color blockedColor = const Color(0x88FF3B30),

  /// The color of the cells where the agent of [clearanceAgentType] does not
  /// fit.
  var Color tooNarrowColor = const Color(0x66FF9500),

  /// The color of the cells next to an obstacle in the heat map of
  /// [NavigationDebugFlag.clearance], when there is no [clearanceAgentType].
  ///
  /// The cells further away blend towards [clearanceFarColor], faster near
  /// the obstacles, where the differences matter most.
  var Color clearanceNearColor = const Color(0x88FF9500),

  /// The color of the cells that are [NavigationGrid.maxClearanceCells] or
  /// more away from any obstacle in the heat map of
  /// [NavigationDebugFlag.clearance], see [clearanceNearColor].
  var Color clearanceFarColor = const Color(0x225AC8FA),

  /// The color of [NavigationDebugFlag.sources].
  var Color sourceColor = const Color(0xFFFFCC00),

  /// The color of [NavigationDebugFlag.dirtyRegions].
  var Color dirtyColor = const Color(0xFF5AC8FA),

  /// The color of the cells that the last search explored, see
  /// [NavigationDebugFlag.searchExplored].
  var Color closedColor = const Color(0x4434C759),

  /// The color of the cells that the last search had still to explore, see
  /// [NavigationDebugFlag.searchExplored].
  var Color openColor = const Color(0x665AC8FA),

  /// The color of [NavigationDebugFlag.path], [NavigationDebugFlag.target],
  /// [NavigationDebugFlag.radius] and [NavigationDebugFlag.desiredVelocity].
  var Color agentColor = const Color(0xFF34C759),

  /// The width of the lines, in world units.
  var double strokeWidth = 1,
}) {
  /// Creates the debug settings, drawing the [defaultFlags] unless other
  /// [flags] are given.
  this;

  /// What is drawn when nothing else is asked for.
  static const Set<NavigationDebugFlag> defaultFlags = {
    NavigationDebugFlag.bounds,
    NavigationDebugFlag.blocked,
    NavigationDebugFlag.areas,
    NavigationDebugFlag.path,
    NavigationDebugFlag.target,
    NavigationDebugFlag.radius,
  };

  /// Everything that can be drawn.
  static const Set<NavigationDebugFlag> allFlags = {
    ...NavigationDebugFlag.values,
  };

  /// What is drawn, which can be changed at any time.
  final Set<NavigationDebugFlag> flags = {...flags};

  /// Whether the given [flag] is drawn.
  bool has(NavigationDebugFlag flag) => flags.contains(flag);

  /// The color that cells of the given [area] are drawn with by
  /// [NavigationDebugFlag.areas], which is different for each area.
  Color areaColor(int area) {
    // Hues that are a golden angle apart are far from the ones before them.
    final hue = (area * 137.508) % 360 / 60;
    double channel(double n) {
      final k = (n + hue) % 6;
      return 1 - 0.8 * max(0, min(min(k, 4 - k), 1));
    }

    return Color.from(
      alpha: 0.45,
      red: channel(5),
      green: channel(3),
      blue: channel(1),
    );
  }

  /// A key that changes when the settings that are cached in a picture
  /// change.
  int get cacheKey => Object.hash(
    Object.hashAllUnordered(flags),
    clearanceAgentType,
    gridColor,
    blockedColor,
    tooNarrowColor,
    clearanceNearColor,
    clearanceFarColor,
    sourceColor,
    strokeWidth,
  );
}
