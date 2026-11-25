import 'package:collection/collection.dart';
import 'package:flame/components.dart';
import 'package:flame/extensions.dart';
import 'package:flame_navigation/src/bake/navigation_baker.dart';
import 'package:flame_navigation/src/bake/navigation_source.dart';
import 'package:flame_navigation/src/core/a_star.dart';
import 'package:flame_navigation/src/core/navigation_agent_type.dart';
import 'package:flame_navigation/src/core/navigation_area.dart';
import 'package:flame_navigation/src/core/navigation_grid.dart';
import 'package:flame_navigation/src/core/navigation_path.dart';

/// A part of the world that agents can find their way through.
///
/// The region bakes the shapes of its [sources] into a [NavigationGrid] that
/// covers its [bounds]. The grid is baked on the first update after the
/// region is added, once the rest of the world is in place, or when it is
/// first needed. Then [findPath] finds paths through it.
///
/// The region is meant to be added to the world, since the [bounds] and the
/// paths are in world coordinates.
///
/// When the world changes, call [bake] to bake the grid again.
class NavigationRegion({
  /// The area of the world that the grid covers.
  required final Rect bounds,

  /// The size of the cells of the grid, in world units.
  ///
  /// Smaller cells follow the obstacles more closely, but make the grid
  /// slower to bake and the paths slower to find.
  final double cellSize = 16,

  /// Where the obstacles and the areas of the world come from.
  Iterable<NavigationSource> sources = const [],

  /// The cost of walking over each area, see [NavigationArea].
  final Map<int, double> areaCosts = const {},

  /// See [NavigationGrid.maxClearanceCells].
  final int maxClearanceCells = 32,

  /// See [NavigationGrid.maxSnapDistance].
  final double? maxSnapDistance,
  super.children,
  super.priority,
  super.key,
}) extends Component {
  /// Creates a region that covers the [bounds] of the world.
  this;

  /// Where the obstacles and the areas of the world come from, which can be
  /// changed before baking.
  final List<NavigationSource> sources = [...sources];

  NavigationGrid? _grid;
  final AStar _aStar = AStar();
  int _revision = 0;

  /// Whether the grid has been baked.
  bool get isBaked => _grid != null;

  /// The baked grid, which is baked first when it is not yet.
  NavigationGrid get grid {
    if (_grid == null) {
      bake();
    }
    return _grid!;
  }

  /// Increases each time that the grid changes, so that the paths found on
  /// it can be found again.
  int get revision => _revision;

  /// Bakes the whole grid again from the [sources].
  void bake() {
    _grid = NavigationBaker.bakeGrid(
      bounds: bounds,
      cellSize: cellSize,
      shapes: NavigationBaker.collect(sources),
      areaCosts: areaCosts,
      maxClearanceCells: maxClearanceCells,
      maxSnapDistance: maxSnapDistance,
    );
    _revision++;
  }

  /// Finds a path for an agent of the given [agentType], see
  /// [AStar.findPath].
  NavigationPath findPath(
    Vector2 from,
    Vector2 to, {
    NavigationAgentType agentType = NavigationAgentType.point,
    bool smooth = true,
  }) {
    return _aStar.findPath(
      grid,
      from,
      to,
      agentType: agentType,
      smooth: smooth,
    );
  }

  /// The region that the [component] should use: the closest
  /// [NavigationRegion] above it, otherwise the one in the game whose
  /// [bounds] contain [position], otherwise any region in the game.
  static NavigationRegion? of(Component component, {Vector2? position}) {
    final ancestor = component.findParent<NavigationRegion>();
    if (ancestor != null) {
      return ancestor;
    }
    final regions = component
        .findGame()
        ?.descendants()
        .whereType<NavigationRegion>()
        .toList();
    if (regions == null || regions.isEmpty) {
      return null;
    }
    if (position != null) {
      final offset = position.toOffset();
      final containing = regions.firstWhereOrNull(
        (region) => region.bounds.contains(offset),
      );
      if (containing != null) {
        return containing;
      }
    }
    return regions.first;
  }

  @override
  void update(double dt) {
    if (_grid == null) {
      bake();
    }
  }
}
