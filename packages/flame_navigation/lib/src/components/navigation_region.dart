import 'dart:math';
import 'dart:ui';

import 'package:collection/collection.dart';
import 'package:flame/components.dart';
import 'package:flame/extensions.dart';
import 'package:flame/game.dart';
import 'package:flame_navigation/src/bake/navigation_baker.dart';
import 'package:flame_navigation/src/bake/navigation_shape.dart';
import 'package:flame_navigation/src/bake/navigation_source.dart';
import 'package:flame_navigation/src/components/navigation_obstacle.dart';
import 'package:flame_navigation/src/core/a_star.dart';
import 'package:flame_navigation/src/core/navigation_agent_type.dart';
import 'package:flame_navigation/src/core/navigation_area.dart';
import 'package:flame_navigation/src/core/navigation_grid.dart';
import 'package:flame_navigation/src/core/navigation_path.dart';
import 'package:flame_navigation/src/debug/navigation_debug.dart';
import 'package:flutter/foundation.dart';

/// A part of the world that agents can find their way through.
///
/// The region bakes the shapes of its [sources], and of the
/// [NavigationObstacle]s that belong to it, into a [NavigationGrid] that
/// covers its [bounds]. The grid is baked on the first update after the
/// region is added, once the rest of the world is in place, or when it is
/// first needed. Then [findPath] finds paths through it.
///
/// The region is meant to be added to the world, since the [bounds] and the
/// paths are in world coordinates.
///
/// When the world changes, call [markDirty] with the part of the world that
/// changed, which is baked again at the next update, or [bake] to bake the
/// whole grid again. [NavigationObstacle]s do that by themselves.
///
/// Baking a big region takes time, so it can also be baked ahead of time,
/// see [NavigationGrid.toBytes], and given as the [grid] that the region
/// starts with.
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

  /// A grid that was baked ahead of time, see [NavigationGrid.fromBytes],
  /// which the region uses instead of baking one.
  ///
  /// It has to be baked with the same [bounds], [cellSize],
  /// [maxClearanceCells] and [maxSnapDistance] as the region. Whatever it
  /// was baked with stays in it: the [sources] and the [NavigationObstacle]s
  /// of the region are baked over it, so they only need to be the ones that
  /// were not baked ahead of time, like the obstacles that move.
  ///
  /// The region bakes into the grid that it is given, so the grid should not
  /// be used elsewhere.
  NavigationGrid? grid,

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
  this
    : assert(
        grid == null ||
            _isGridOf(
              grid,
              bounds: bounds,
              cellSize: cellSize,
              maxClearanceCells: maxClearanceCells,
              maxSnapDistance: maxSnapDistance,
            ),
        'The grid was not baked with the same bounds, cell size, maximum '
        'clearance and snap distance as the region',
      ),
      super(priority: priority) {
    if (grid != null) {
      grid.setAreaCosts(areaCosts);
      _gridRevision = grid.revision;
    }
  }

  /// Whether the [grid] is the one that [NavigationBaker.bakeGrid] bakes
  /// with these settings.
  static bool _isGridOf(
    NavigationGrid grid, {
    required Rect bounds,
    required double cellSize,
    required int maxClearanceCells,
    required double? maxSnapDistance,
  }) =>
      grid.origin == Vector2(bounds.left, bounds.top) &&
      grid.cellSize == cellSize &&
      grid.columns == max(1, (bounds.width / cellSize).ceil()) &&
      grid.rows == max(1, (bounds.height / cellSize).ceil()) &&
      grid.maxClearanceCells == maxClearanceCells &&
      grid.maxSnapDistance == maxSnapDistance;

  /// The default priority of a region, so that the debug views are drawn
  /// over the rest of the world.
  static const int debugPriority = 1 << 20;

  /// Where the obstacles and the areas of the world come from, which can be
  /// changed before baking.
  final List<NavigationSource> sources = [...sources];

  /// How the region, and the agents that use it, are drawn when [debugMode]
  /// is true.
  NavigationDebug debug = debug ?? NavigationDebug();

  NavigationGrid? _grid = grid;

  /// The areas of the grid that was given, which the region bakes over.
  final Uint8List? _baseAreas = grid == null
      ? null
      : Uint8List.fromList(grid.areas);

  List<NavigationShape> _shapes = const [];
  final AStar _aStar = AStar();
  final NavigationSearchRecorder _recorder = NavigationSearchRecorder();
  final List<Rect> _dirty = [];
  final Set<NavigationObstacle> _obstacles = {};
  final List<({Rect rect, double age})> _flashes = [];
  int _revision = 0;

  /// The [NavigationGrid.revision] that [revision] last counted, to notice
  /// the changes made to the grid directly.
  int _gridRevision = -1;

  /// Whether the grid has been baked, or was given.
  bool get isBaked => _grid != null;

  /// The baked grid, which is baked first when it is not yet.
  NavigationGrid get grid {
    if (_needsBake) {
      bake();
    }
    return _grid!;
  }

  /// Whether the region was ever baked, rather than only given a grid.
  bool _hasBaked = false;

  /// Whether the grid has to be baked before it is used: when there is none
  /// yet, or when the [sources] were never baked over the one that was given.
  bool get _needsBake => _grid == null || (!_hasBaked && sources.isNotEmpty);

  /// Increases each time that the grid changes, so that the paths found on
  /// it can be found again.
  ///
  /// That includes the changes made to the [grid] directly, for example
  /// with [NavigationGrid.setAreaCosts].
  int get revision {
    final grid = _grid;
    if (grid != null && grid.revision != _gridRevision) {
      _gridRevision = grid.revision;
      _revision++;
    }
    return _revision;
  }

  /// Counts a change that the region made to its grid.
  void _changed() {
    _gridRevision = _grid!.revision;
    _revision++;
  }

  /// The shapes that were baked the last time, which
  /// [NavigationDebugFlag.sources] draws.
  List<NavigationShape> get bakedShapes => _shapes;

  /// The [NavigationObstacle]s that belong to this region.
  Iterable<NavigationObstacle> get obstacles => _obstacles;

  /// Bakes the whole grid again from the [sources] and the [obstacles], over
  /// the [grid] that was given, if any.
  ///
  /// Once there is a grid, it is baked in place, so it keeps the costs that
  /// were set with [NavigationGrid.setAreaCosts].
  void bake() {
    _sourcesChanged = true;
    _shapes = _collect();
    final grid = _grid;
    if (grid != null) {
      NavigationBaker.rebake(grid, grid.bounds, _shapes, baseAreas: _baseAreas);
    } else {
      _grid = NavigationBaker.bakeGrid(
        bounds: bounds,
        cellSize: cellSize,
        shapes: _shapes,
        areaCosts: areaCosts,
        maxClearanceCells: maxClearanceCells,
        maxSnapDistance: maxSnapDistance,
      );
    }
    _hasBaked = true;
    _dirty.clear();
    _changed();
  }

  /// Marks the [rect] of the world as changed, for example where an obstacle
  /// was added, moved or removed, so that it is baked again at the next
  /// update.
  ///
  /// When something moves, mark both where it was and where it is now. The
  /// rectangles that are marked in the same update are baked together, which
  /// is much faster than baking the whole grid again, see [bake].
  ///
  /// The [sources] are read again for the next bake, since what they give
  /// may have changed, like a hitbox that moved.
  void markDirty(Rect rect) {
    _sourcesChanged = true;
    _markDirty(rect);
  }

  void _markDirty(Rect rect) {
    // Before the first bake, the whole grid is baked anyway.
    if (_grid != null && rect.overlaps(bounds)) {
      _dirty.add(rect);
    }
  }

  /// Adds an [obstacle] to the region, which [NavigationObstacle] does by
  /// itself.
  void addObstacle(NavigationObstacle obstacle) {
    if (_obstacles.add(obstacle)) {
      _markDirty(obstacle.bakedBounds);
    }
  }

  /// Removes an [obstacle] from the region, which [NavigationObstacle] does by
  /// itself.
  void removeObstacle(NavigationObstacle obstacle) {
    if (_obstacles.remove(obstacle)) {
      _markDirty(obstacle.bakedBounds);
    }
  }

  /// Bakes an [obstacle] of the region again where it is now, and where it
  /// was: [from], which [NavigationObstacle] does by itself when it moves.
  ///
  /// Unlike [markDirty], this doesn't read the [sources] again, since only
  /// the obstacle changed.
  void moveObstacle(NavigationObstacle obstacle, Rect from) {
    if (_obstacles.contains(obstacle)) {
      _markDirty(from);
      _markDirty(obstacle.bakedBounds);
    }
  }

  /// The shapes of the [sources] the last time that they were read.
  List<NavigationShape> _sourceShapes = const [];

  /// Whether the [sources] have to be read again for the next bake.
  bool _sourcesChanged = true;

  /// The shapes of the [sources], and the ones that the [obstacles] were last
  /// baked as.
  ///
  /// The sources are only read again when they may have changed, since that
  /// can mean looking at every component of the world.
  List<NavigationShape> _collect() {
    if (_sourcesChanged) {
      _sourceShapes = NavigationBaker.collect(sources);
      _sourcesChanged = false;
    }
    return [
      ..._sourceShapes,
      for (final obstacle in _obstacles) ...obstacle.bakedShapes,
    ];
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

  /// The regions that are mounted in each game, so that [of] doesn't need
  /// to look through the whole game for them.
  static final Expando<List<NavigationRegion>> _regionsOfGame = Expando();

  /// The game that the region was mounted in.
  FlameGame? _game;

  /// The region that the [component] should use: the closest
  /// [NavigationRegion] above it, otherwise the one in the game whose
  /// [bounds] contain [position], otherwise any region in the game.
  static NavigationRegion? of(Component component, {Vector2? position}) {
    final ancestor = component.findParent<NavigationRegion>();
    if (ancestor != null) {
      return ancestor;
    }
    final game = component.findGame();
    final regions = game == null ? null : _regionsOfGame[game];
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
  @mustCallSuper
  void update(double dt) {
    super.update(dt);
    if (_needsBake) {
      bake();
    } else if (_dirty.isNotEmpty) {
      _shapes = _collect();
      for (final rect in _mergeOverlapping(_dirty)) {
        NavigationBaker.rebake(_grid!, rect, _shapes, baseAreas: _baseAreas);
        if (debugMode) {
          _flashes.add((rect: rect, age: 0));
        }
      }
      _dirty.clear();
      _changed();
    }
    for (var i = _flashes.length - 1; i >= 0; i--) {
      final (:rect, :age) = _flashes[i];
      if (age + dt >= _flashDuration) {
        _flashes.removeAt(i);
      } else {
        _flashes[i] = (rect: rect, age: age + dt);
      }
    }
  }

  /// Merges the [rects] that overlap, until none of them do.
  static List<Rect> _mergeOverlapping(List<Rect> rects) {
    final merged = <Rect>[];
    for (var rect in rects) {
      // A rectangle that grows can overlap the ones that it did not before,
      // so they are looked at again until it stops growing.
      var grew = true;
      while (grew) {
        grew = false;
        for (var i = merged.length - 1; i >= 0; i--) {
          if (merged[i].overlaps(rect)) {
            rect = rect.expandToInclude(merged.removeAt(i));
            grew = true;
          }
        }
      }
      merged.add(rect);
    }
    return merged;
  }

  /// How long the parts of the grid that were baked again flash for, see
  /// [NavigationDebugFlag.dirtyRegions].
  static const double _flashDuration = 0.5;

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
    if (debug.has(NavigationDebugFlag.dirtyRegions)) {
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = debug.strokeWidth;
      for (final (:rect, :age) in _flashes) {
        final opacity = 1 - age / _flashDuration;
        stroke.color = debug.dirtyColor.withValues(
          alpha: debug.dirtyColor.a * opacity,
        );
        canvas.drawRect(rect, stroke);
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
  @mustCallSuper
  void onMount() {
    super.onMount();
    final game = _game = findGame();
    if (game != null) {
      (_regionsOfGame[game] ??= []).add(this);
    }
  }

  @override
  @mustCallSuper
  void onRemove() {
    final game = _game;
    if (game != null) {
      _regionsOfGame[game]?.remove(this);
    }
    _game = null;
    _picture?.dispose();
    _picture = null;
    super.onRemove();
  }
}
