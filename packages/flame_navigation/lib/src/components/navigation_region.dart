import 'dart:math';
import 'dart:ui';

import 'package:collection/collection.dart';
import 'package:flame/components.dart';
import 'package:flame/extensions.dart';
import 'package:flame_navigation/src/bake/navigation_baker.dart';
import 'package:flame_navigation/src/bake/navigation_shape.dart';
import 'package:flame_navigation/src/bake/navigation_source.dart';
import 'package:flame_navigation/src/core/a_star.dart';
import 'package:flame_navigation/src/core/navigation_agent_type.dart';
import 'package:flame_navigation/src/core/navigation_area.dart';
import 'package:flame_navigation/src/core/navigation_grid.dart';
import 'package:flame_navigation/src/core/navigation_path.dart';
import 'package:flame_navigation/src/debug/navigation_debug.dart';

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
///
/// When [debugMode] is true, the grid is drawn as set by [debug].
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

  /// How the region is drawn when [debugMode] is true.
  NavigationDebug? debug,
  super.children,
  super.key,

  /// The priority of the region, which is high by default so that the debug
  /// views are drawn over the world.
  int priority = NavigationRegion.debugPriority,
}) extends Component {
  /// Creates a region that covers the [bounds] of the world.
  this : super(priority: priority);

  /// The default priority of a region, so that the debug views are drawn
  /// over the rest of the world.
  static const int debugPriority = 1 << 20;

  /// Where the obstacles and the areas of the world come from, which can be
  /// changed before baking.
  final List<NavigationSource> sources = [...sources];

  /// How the region, and the agents that use it, are drawn when [debugMode]
  /// is true.
  NavigationDebug debug = debug ?? NavigationDebug();

  NavigationGrid? _grid;
  List<NavigationShape> _shapes = const [];
  final AStar _aStar = AStar();
  final NavigationSearchRecorder _recorder = NavigationSearchRecorder();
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

  /// The shapes that were baked the last time, which
  /// [NavigationDebugFlag.sources] draws.
  List<NavigationShape> get bakedShapes => _shapes;

  /// Bakes the whole grid again from the [sources].
  void bake() {
    _shapes = NavigationBaker.collect(sources);
    _grid = NavigationBaker.bakeGrid(
      bounds: bounds,
      cellSize: cellSize,
      shapes: _shapes,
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
    // Recording costs a little, so it is only done when it is drawn.
    final record = debugMode && debug.has(NavigationDebugFlag.searchExplored);
    return _aStar.findPath(
      grid,
      from,
      to,
      agentType: agentType,
      smooth: smooth,
      recorder: record ? _recorder : null,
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

  Picture? _picture;
  Object? _pictureKey;

  @override
  void renderDebugMode(Canvas canvas) {
    final grid = _grid;
    if (grid == null) {
      return;
    }
    final key = (grid, grid.revision, _shapes, debug.cacheKey);
    if (_picture == null || _pictureKey != key) {
      _picture?.dispose();
      _picture = _record(grid);
      _pictureKey = key;
    }
    canvas.drawPicture(_picture!);

    if (debug.has(NavigationDebugFlag.searchExplored)) {
      final paint = _cellPaint()..color = debug.closedColor;
      for (final cell in _recorder.closed) {
        canvas.drawRect(grid.cellRect(cell), paint);
      }
      paint.color = debug.openColor;
      for (final cell in _recorder.open) {
        canvas.drawRect(grid.cellRect(cell), paint);
      }
    }
  }

  Picture _record(NavigationGrid grid) {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final fill = _cellPaint();
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = debug.strokeWidth;
    final cellCount = grid.nodeCount;

    if (debug.has(NavigationDebugFlag.clearance)) {
      final agentType = debug.clearanceAgentType;
      if (agentType != null) {
        // Only the cells where the agent does not fit, not the ones that its
        // area mask keeps it out of.
        final minClearance = grid.requiredClearance(agentType);
        fill.color = debug.tooNarrowColor;
        for (var i = 0; i < cellCount; i++) {
          if (grid.areas[i] != NavigationArea.blocked &&
              grid.clearance[i] < minClearance) {
            canvas.drawRect(grid.cellRect(i), fill);
          }
        }
      } else {
        final maxClearance =
            grid.maxClearanceCells * NavigationGrid.clearanceScale;
        for (var i = 0; i < cellCount; i++) {
          if (grid.areas[i] == NavigationArea.blocked) {
            continue;
          }
          final t = min(1.0, grid.clearance[i] / maxClearance);
          fill.color = Color.lerp(
            debug.clearanceNearColor,
            debug.clearanceFarColor,
            sqrt(t),
          )!;
          canvas.drawRect(grid.cellRect(i), fill);
        }
      }
    }
    if (debug.has(NavigationDebugFlag.areas)) {
      for (var i = 0; i < cellCount; i++) {
        final area = grid.areas[i];
        if (area != NavigationArea.walkable && area != NavigationArea.blocked) {
          fill.color = debug.areaColor(area);
          canvas.drawRect(grid.cellRect(i), fill);
        }
      }
    }
    if (debug.has(NavigationDebugFlag.blocked)) {
      fill.color = debug.blockedColor;
      for (var i = 0; i < cellCount; i++) {
        if (grid.areas[i] == NavigationArea.blocked) {
          canvas.drawRect(grid.cellRect(i), fill);
        }
      }
    }
    final gridBounds = grid.bounds;
    if (debug.has(NavigationDebugFlag.grid)) {
      stroke.color = debug.gridColor.withValues(alpha: debug.gridColor.a / 2);
      for (var x = 1; x < grid.columns; x++) {
        final dx = gridBounds.left + x * grid.cellSize;
        canvas.drawLine(
          Offset(dx, gridBounds.top),
          Offset(dx, gridBounds.bottom),
          stroke,
        );
      }
      for (var y = 1; y < grid.rows; y++) {
        final dy = gridBounds.top + y * grid.cellSize;
        canvas.drawLine(
          Offset(gridBounds.left, dy),
          Offset(gridBounds.right, dy),
          stroke,
        );
      }
    }
    if (debug.has(NavigationDebugFlag.bounds)) {
      stroke.color = debug.gridColor;
      canvas.drawRect(gridBounds, stroke);
    }
    if (debug.has(NavigationDebugFlag.sources)) {
      stroke.color = debug.sourceColor;
      for (final shape in _shapes) {
        switch (shape) {
          case NavigationPolygon(:final vertices):
            canvas.drawPath(
              Path()..addPolygon(
                [for (final vertex in vertices) vertex.toOffset()],
                true,
              ),
              stroke,
            );
          case NavigationCircle(:final center, :final radius):
            canvas.drawCircle(center.toOffset(), radius, stroke);
        }
      }
    }
    return recorder.endRecording();
  }

  /// A paint for the cells, without anti-aliasing: the cells are drawn one
  /// by one and see-through, so the blended pixels along their sides would
  /// show as lines between them when the world is scaled.
  static Paint _cellPaint() => Paint()..isAntiAlias = false;

  @override
  void onRemove() {
    _picture?.dispose();
    _picture = null;
    super.onRemove();
  }
}
