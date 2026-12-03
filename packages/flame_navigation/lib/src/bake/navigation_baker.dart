import 'dart:math';
import 'dart:typed_data';

import 'package:flame/extensions.dart';
import 'package:flame_navigation/src/bake/navigation_shape.dart';
import 'package:flame_navigation/src/bake/navigation_source.dart';
import 'package:flame_navigation/src/core/navigation_area.dart';
import 'package:flame_navigation/src/core/navigation_grid.dart';

/// Bakes [NavigationShape]s into a [NavigationGrid] that agents can find their
/// way through.
///
/// Baking marks the cells of the grid with the areas of the shapes that cover
/// them, then measures how far each cell is from the closest obstacle, so that
/// agents of any size can use the same grid.
///
/// A cell is blocked when an obstacle covers any part of it, even a small
/// one, so that agents never walk into obstacles. A cell belongs to an area
/// when its center is inside of the area's shape, and when several areas
/// cover the same cell, the last one wins.
abstract final class NavigationBaker() {
  /// The baker only has static members, so it is never created.
  this;

  /// Collects the shapes of all the [sources], see [NavigationSource.collect].
  static List<NavigationShape> collect(Iterable<NavigationSource> sources) => [
    for (final source in sources) ...source.collect(),
  ];

  /// Bakes the [shapes] into a new grid that covers the [bounds] of the world
  /// with cells of the given [cellSize].
  ///
  /// See [NavigationGrid] for [areaCosts], [maxClearanceCells] and
  /// [maxSnapDistance].
  static NavigationGrid bakeGrid({
    required Rect bounds,
    required double cellSize,
    required Iterable<NavigationShape> shapes,
    Map<int, double> areaCosts = const {},
    int maxClearanceCells = 32,
    double? maxSnapDistance,
  }) {
    final grid = NavigationGrid(
      origin: Vector2(bounds.left, bounds.top),
      cellSize: cellSize,
      columns: max(1, (bounds.width / cellSize).ceil()),
      rows: max(1, (bounds.height / cellSize).ceil()),
      areaCosts: areaCosts,
      maxClearanceCells: maxClearanceCells,
      maxSnapDistance: maxSnapDistance,
    );
    final window = _CellWindow(0, 0, grid.columns, grid.rows);
    _markCells(grid, shapes, window);
    _computeClearance(grid, window);
    grid.revision++;
    return grid;
  }

  /// Bakes again the part of the [grid] that the [region] of the world
  /// covers, for example after an obstacle was added, moved or removed there.
  ///
  /// The [shapes] are all of the shapes of the world, like for [bakeGrid],
  /// but only the ones that overlap the [region] are baked. The result is the
  /// same as baking the whole grid again with the [shapes], but much faster
  /// when the [region] is small.
  ///
  /// When something moves, rebake both where it was and where it is now.
  ///
  /// The cells start from the [NavigationArea.walkable] area before the
  /// [shapes] are baked, or from the [baseAreas] when they are given, one
  /// per cell like [NavigationGrid.areas]: for example the areas of a grid
  /// that was baked ahead of time, so that what it was baked with is kept.
  /// The [shapes] are baked over them, but the blocked cells of the
  /// [baseAreas] stay blocked.
  static void rebake(
    NavigationGrid grid,
    Rect region,
    Iterable<NavigationShape> shapes, {
    Uint8List? baseAreas,
  }) {
    assert(
      baseAreas == null || baseAreas.length == grid.nodeCount,
      'There must be one base area for each cell of the grid',
    );
    final window = _CellWindow.covering(grid, region);
    if (window.isEmpty) {
      return;
    }
    for (var row = window.top; row < window.bottom; row++) {
      final start = grid.indexOf(window.left, row);
      final end = grid.indexOf(window.right, row);
      if (baseAreas == null) {
        grid.areas.fillRange(start, end, NavigationArea.walkable);
      } else {
        grid.areas.setRange(start, end, baseAreas, start);
      }
    }
    final windowRect = window.rectIn(grid);
    _markCells(
      grid,
      shapes.where((shape) => shape.bounds.overlaps(windowRect)),
      window,
    );
    if (baseAreas != null) {
      // The obstacles of the base win over the areas of the shapes, like
      // every obstacle does.
      for (var row = window.top; row < window.bottom; row++) {
        for (
          var i = grid.indexOf(window.left, row);
          i < grid.indexOf(window.right, row);
          i++
        ) {
          if (baseAreas[i] == NavigationArea.blocked) {
            grid.areas[i] = NavigationArea.blocked;
          }
        }
      }
    }
    // The clearance of the cells around the window can change too, up to as
    // far as it is measured.
    _computeClearance(grid, window.inflate(grid.maxClearanceCells, grid));
    grid.revision++;
  }

  /// Marks the cells in the [window] with the areas of the [shapes] that
  /// cover them, then blocks the cells that the obstacles cover, so that
  /// obstacles win over areas.
  static void _markCells(
    NavigationGrid grid,
    Iterable<NavigationShape> shapes,
    _CellWindow window,
  ) {
    final obstacles = <NavigationShape>[];
    for (final shape in shapes) {
      if (shape.isObstacle) {
        obstacles.add(shape);
        continue;
      }
      switch (shape) {
        case NavigationPolygon():
          _fillPolygonCenters(grid, shape.vertices, shape.area, window);
        case NavigationCircle():
          _fillCircle(grid, shape, shape.area, window, conservative: false);
      }
    }
    // The obstacles are baked last, so that they win over the areas.
    for (final shape in obstacles) {
      switch (shape) {
        case NavigationPolygon():
          _fillPolygonCenters(
            grid,
            shape.vertices,
            NavigationArea.blocked,
            window,
          );
          _fillPolygonEdges(grid, shape.vertices, window);
        case NavigationCircle():
          _fillCircle(
            grid,
            shape,
            NavigationArea.blocked,
            window,
            conservative: true,
          );
      }
    }
  }

  /// Sets the [area] of the cells whose center is inside of the polygon,
  /// with the even-odd rule.
  static void _fillPolygonCenters(
    NavigationGrid grid,
    List<Vector2> vertices,
    int area,
    _CellWindow window,
  ) {
    final origin = grid.origin;
    final cellSize = grid.cellSize;
    var top = double.infinity;
    var bottom = double.negativeInfinity;
    for (final vertex in vertices) {
      top = min(top, vertex.y);
      bottom = max(bottom, vertex.y);
    }
    final firstRow = max(
      window.top,
      ((top - origin.y) / cellSize - 0.5).ceil(),
    );
    final lastRow = min(
      window.bottom - 1,
      ((bottom - origin.y) / cellSize - 0.5).floor(),
    );
    // A center that is exactly on an edge of the polygon is not inside of it,
    // so that shapes whose edges go through the centers of cells are not
    // shifted towards one side. The rows are crossed twice, counting the
    // vertices that are at the height of the centers once as above them and
    // once as below them, and only the cells that are inside both times are
    // filled.
    final crossings = <double>[];
    final above = <int>[];
    final below = <int>[];
    for (var row = firstRow; row <= lastRow; row++) {
      final y = origin.y + (row + 0.5) * cellSize;
      _columnSpans(grid, vertices, y, window, crossings, above, above: true);
      _columnSpans(grid, vertices, y, window, crossings, below, above: false);
      var i = 0;
      var j = 0;
      while (i < above.length && j < below.length) {
        final first = max(above[i], below[j]);
        final last = min(above[i + 1], below[j + 1]);
        for (var column = first; column <= last; column++) {
          grid.areas[grid.indexOf(column, row)] = area;
        }
        if (above[i + 1] < below[j + 1]) {
          i += 2;
        } else {
          j += 2;
        }
      }
    }
  }

  /// Writes into [spans] the first and last columns of each run of cells in
  /// the [window] whose center is strictly inside of the polygon at the
  /// height [y], with the even-odd rule.
  ///
  /// The vertices that are exactly at the height [y] are counted as being
  /// [above] it, or below it.
  static void _columnSpans(
    NavigationGrid grid,
    List<Vector2> vertices,
    double y,
    _CellWindow window,
    List<double> crossings,
    List<int> spans, {
    required bool above,
  }) {
    final originX = grid.origin.x;
    final cellSize = grid.cellSize;
    crossings.clear();
    spans.clear();
    for (var i = 0; i < vertices.length; i++) {
      final a = vertices[i];
      final b = vertices[(i + 1) % vertices.length];
      final crosses = above ? (a.y <= y) != (b.y <= y) : (a.y < y) != (b.y < y);
      if (crosses) {
        crossings.add(a.x + (y - a.y) * (b.x - a.x) / (b.y - a.y));
      }
    }
    crossings.sort();
    for (var i = 0; i + 1 < crossings.length; i += 2) {
      // The cells whose center is in (start, end).
      final first = max(
        window.left,
        ((crossings[i] - originX) / cellSize - 0.5).floor() + 1,
      );
      final last = min(
        window.right - 1,
        ((crossings[i + 1] - originX) / cellSize - 0.5).ceil() - 1,
      );
      if (first <= last) {
        spans
          ..add(first)
          ..add(last);
      }
    }
  }

  /// Blocks the cells that the edges of the polygon go through, so that the
  /// cells that the polygon only partly covers are blocked as well.
  ///
  /// An edge that only runs along the side of a cell does not block it, so
  /// that obstacles that are aligned with the grid do not grow.
  static void _fillPolygonEdges(
    NavigationGrid grid,
    List<Vector2> vertices,
    _CellWindow window,
  ) {
    final origin = grid.origin;
    final cellSize = grid.cellSize;
    for (var i = 0; i < vertices.length; i++) {
      final a = vertices[i];
      final b = vertices[(i + 1) % vertices.length];
      final ax = (a.x - origin.x) / cellSize;
      final ay = (a.y - origin.y) / cellSize;
      final bx = (b.x - origin.x) / cellSize;
      final by = (b.y - origin.y) / cellSize;
      final firstRow = max(window.top, min(ay, by).floor() - 1);
      final lastRow = min(window.bottom - 1, max(ay, by).floor());
      for (var row = firstRow; row <= lastRow; row++) {
        // The part of the edge that is within the row.
        double fromX;
        double toX;
        if (ay == by) {
          fromX = min(ax, bx);
          toX = max(ax, bx);
        } else {
          final t0 = ((row - ay) / (by - ay)).clamp(0.0, 1.0);
          final t1 = ((row + 1 - ay) / (by - ay)).clamp(0.0, 1.0);
          final x0 = ax + (bx - ax) * t0;
          final x1 = ax + (bx - ax) * t1;
          fromX = min(x0, x1);
          toX = max(x0, x1);
        }
        final firstColumn = max(window.left, fromX.floor() - 1);
        final lastColumn = min(window.right - 1, toX.floor());
        for (var column = firstColumn; column <= lastColumn; column++) {
          if (_crossesCell(ax, ay, bx, by, column, row)) {
            grid.areas[grid.indexOf(column, row)] = NavigationArea.blocked;
          }
        }
      }
    }
  }

  /// Whether the segment from (ax, ay) to (bx, by) goes through the inside
  /// of the cell at [column], [row], with the Liang-Barsky algorithm.
  static bool _crossesCell(
    double ax,
    double ay,
    double bx,
    double by,
    int column,
    int row,
  ) {
    const epsilon = 1e-6;
    final dx = bx - ax;
    final dy = by - ay;
    var t0 = 0.0;
    var t1 = 1.0;
    bool clip(double p, double q) {
      if (p == 0) {
        return q > 0;
      }
      final t = q / p;
      if (p < 0) {
        if (t > t1) {
          return false;
        }
        t0 = max(t0, t);
      } else {
        if (t < t0) {
          return false;
        }
        t1 = min(t1, t);
      }
      return true;
    }

    return clip(-dx, ax - (column + epsilon)) &&
        clip(dx, (column + 1 - epsilon) - ax) &&
        clip(-dy, ay - (row + epsilon)) &&
        clip(dy, (row + 1 - epsilon) - ay) &&
        t0 < t1;
  }

  /// Sets the [area] of the cells whose center is inside of the [circle], or
  /// of all the cells that it overlaps when [conservative] is true.
  static void _fillCircle(
    NavigationGrid grid,
    NavigationCircle circle,
    int area,
    _CellWindow window, {
    required bool conservative,
  }) {
    final cells = _CellWindow.covering(grid, circle.bounds).intersect(window);
    final cellSize = grid.cellSize;
    final radius2 = circle.radius * circle.radius;
    for (var row = cells.top; row < cells.bottom; row++) {
      final top = grid.origin.y + row * cellSize;
      for (var column = cells.left; column < cells.right; column++) {
        final left = grid.origin.x + column * cellSize;
        final double x;
        final double y;
        if (conservative) {
          x = circle.center.x.clamp(left, left + cellSize);
          y = circle.center.y.clamp(top, top + cellSize);
        } else {
          x = left + cellSize / 2;
          y = top + cellSize / 2;
        }
        final dx = x - circle.center.x;
        final dy = y - circle.center.y;
        if (dx * dx + dy * dy < radius2) {
          grid.areas[grid.indexOf(column, row)] = area;
        }
      }
    }
  }

  /// Measures the clearance of the cells in the [target] window, see
  /// [NavigationGrid.clearance], with the exact Euclidean distance transform
  /// of Felzenszwalb and Huttenlocher.
  ///
  /// The point of a blocked cell that is the closest to the center of
  /// another cell is always a multiple of half a cell away from the grid's
  /// corner: a corner of the blocked cell, the middle of one of its edges,
  /// or a point straight across from the center. So the distances are
  /// measured on a lattice of points half a cell apart, where every point
  /// that touches a blocked cell is blocked, which gives the exact distance
  /// from each center to the closest blocked cell.
  ///
  /// The squared distances are measured first along each column of the
  /// lattice, then along each row, in a buffer that has a ring of blocked
  /// cells around it, which stands for the cells just outside of the grid.
  ///
  /// Since the clearance is never more than [NavigationGrid.maxClearanceCells],
  /// the cells outside of the [target] that are further than that from it
  /// cannot change it, so only the cells up to that far are read.
  static void _computeClearance(NavigationGrid grid, _CellWindow target) {
    const scale = NavigationGrid.clearanceScale;
    final cap = grid.maxClearanceCells * scale;
    final window = target.inflate(grid.maxClearanceCells, grid);
    // The cell at column x and row y of the buffer, with the ring, covers the
    // points from 2x to 2x + 2 and from 2y to 2y + 2 of the lattice.
    final width = 2 * (window.width + 2) + 1;
    final height = 2 * (window.height + 2) + 1;
    final squared = Float64List(width * height)
      ..fillRange(0, width * height, double.infinity);
    void block(int x, int y) {
      for (var py = 2 * y; py <= 2 * y + 2; py++) {
        squared.fillRange(py * width + 2 * x, py * width + 2 * x + 3, 0);
      }
    }

    for (var y = 0; y < window.height + 2; y++) {
      final row = window.top + y - 1;
      for (var x = 0; x < window.width + 2; x++) {
        final column = window.left + x - 1;
        final isRing =
            y == 0 || x == 0 || y == window.height + 1 || x == window.width + 1;
        if (isRing ||
            grid.areas[grid.indexOf(column, row)] == NavigationArea.blocked) {
          block(x, y);
        }
      }
    }

    final transform = _DistanceTransform(max(width, height));
    for (var x = 0; x < width; x++) {
      transform.run(squared, x, width, height);
    }
    for (var y = 0; y < height; y++) {
      transform.run(squared, y * width, 1, width);
    }

    for (var row = target.top; row < target.bottom; row++) {
      final y = 2 * (row - window.top + 1) + 1;
      for (var column = target.left; column < target.right; column++) {
        final x = 2 * (column - window.left + 1) + 1;
        // The lattice is half a cell apart, and the result is rounded down,
        // so that agents are never told that they fit where they do not.
        final distance = (sqrt(squared[y * width + x]) * scale / 2).floor();
        grid.clearance[grid.indexOf(column, row)] = min(distance, cap);
      }
    }
  }
}

/// The one-dimensional squared distance transform of Felzenszwalb and
/// Huttenlocher, with buffers that are reused for each line.
///
/// Each value of a line is seen as a parabola, `(p - q)^2 + values[q]`, and
/// the result at each position `p` is the lowest of them, found from their
/// lower envelope in linear time.
class _DistanceTransform(int maxLength) {
  /// The positions of the parabolas in the lower envelope.
  final Int32List _parabolas = Int32List(maxLength);

  /// Where each parabola of the lower envelope starts being the lowest.
  final Float64List _starts = Float64List(maxLength + 1);

  /// A copy of the line, since the results are written over it.
  final Float64List _line = Float64List(maxLength);

  /// Transforms the [length] values of [values] that start at [offset] and
  /// are [stride] apart, in place.
  void run(Float64List values, int offset, int stride, int length) {
    for (var i = 0; i < length; i++) {
      _line[i] = values[offset + i * stride];
    }
    var count = 0;
    for (var q = 0; q < length; q++) {
      if (_line[q] == double.infinity) {
        continue;
      }
      if (count == 0) {
        _parabolas[0] = q;
        _starts[0] = double.negativeInfinity;
        _starts[1] = double.infinity;
        count = 1;
        continue;
      }
      var start = _intersection(q, _parabolas[count - 1]);
      while (start <= _starts[count - 1]) {
        count--;
        start = _intersection(q, _parabolas[count - 1]);
      }
      _parabolas[count] = q;
      _starts[count] = start;
      _starts[count + 1] = double.infinity;
      count++;
    }
    if (count == 0) {
      return;
    }
    var k = 0;
    for (var p = 0; p < length; p++) {
      while (_starts[k + 1] < p) {
        k++;
      }
      final q = _parabolas[k];
      values[offset + p * stride] = (p - q) * (p - q) + _line[q];
    }
  }

  /// Where the parabolas at the positions [q] and [r] cross.
  double _intersection(int q, int r) =>
      ((_line[q] + q * q) - (_line[r] + r * r)) / (2 * q - 2 * r);
}

/// A rectangle of cells, from [left] and [top] included to [right] and
/// [bottom] excluded.
class const _CellWindow(
  final int left,
  final int top,
  final int right,
  final int bottom,
) {
  /// The cells of the [grid] that the given world [rect] overlaps.
  factory _CellWindow.covering(NavigationGrid grid, Rect rect) {
    final cellSize = grid.cellSize;
    return _CellWindow(
      max(0, ((rect.left - grid.origin.x) / cellSize).floor()),
      max(0, ((rect.top - grid.origin.y) / cellSize).floor()),
      min(grid.columns, ((rect.right - grid.origin.x) / cellSize).ceil()),
      min(grid.rows, ((rect.bottom - grid.origin.y) / cellSize).ceil()),
    );
  }

  int get width => right - left;
  int get height => bottom - top;
  bool get isEmpty => width <= 0 || height <= 0;

  /// The rectangle of the world that the cells cover in the [grid].
  Rect rectIn(NavigationGrid grid) => Rect.fromLTRB(
    grid.origin.x + left * grid.cellSize,
    grid.origin.y + top * grid.cellSize,
    grid.origin.x + right * grid.cellSize,
    grid.origin.y + bottom * grid.cellSize,
  );

  _CellWindow intersect(_CellWindow other) => _CellWindow(
    max(left, other.left),
    max(top, other.top),
    min(right, other.right),
    min(bottom, other.bottom),
  );

  /// Grows the window by [cells] on each side, within the [grid].
  _CellWindow inflate(int cells, NavigationGrid grid) => _CellWindow(
    max(0, left - cells),
    max(0, top - cells),
    min(grid.columns, right + cells),
    min(grid.rows, bottom + cells),
  );
}
