import 'dart:math';
import 'dart:typed_data';

import 'package:flame/extensions.dart';
import 'package:flame_navigation/src/core/navigation_agent_type.dart';
import 'package:flame_navigation/src/core/navigation_area.dart';
import 'package:flame_navigation/src/core/navigation_graph.dart';

/// A navigation graph made of square cells, the result of baking the world
/// with a `NavigationBaker`.
///
/// Each cell belongs to an area, see [NavigationArea], and knows how far it is
/// from the closest blocked cell (its clearance), so that a single grid can be
/// shared by agents of any size: an agent only walks over the cells where it
/// fits, see [isWalkable]. The edges of the grid count as blocked, so agents
/// stay inside of it.
///
/// Agents move between a cell and its eight neighbors, but never cut the
/// corner of a cell they cannot walk over.
///
/// Since baking takes time, a grid can be baked ahead of time and saved with
/// [toBytes], then loaded with [NavigationGrid.fromBytes].
class NavigationGrid({
  required Vector2 origin,

  /// The size of each (square) cell, in world units.
  required final double cellSize,

  /// The number of cells in each row.
  required final int columns,

  /// The number of rows of cells.
  required final int rows,

  /// The greatest clearance that is measured, in cells.
  ///
  /// A cell that is further from all obstacles than this is treated as if it
  /// was exactly this far, which limits how big the agents on the grid can
  /// be, see [maxAgentRadius]. A smaller value makes rebaking a part of the
  /// grid faster.
  final int maxClearanceCells = 32,

  /// How far from a position [nodeAt] looks for a walkable cell, in world
  /// units, or null for 4 cells.
  final double? maxSnapDistance,
  Map<int, double> areaCosts = const {},
}) implements NavigationGraph {
  /// Creates a grid where every cell is in the [NavigationArea.walkable] area.
  ///
  /// The [clearance] of every cell starts at 0, so no agent can walk on the
  /// grid until it is filled in. The [origin] is copied, so changing the
  /// given vector later does not move the grid. A grid is usually made by a
  /// `NavigationBaker` rather than directly.
  this
    : assert(cellSize > 0, 'The cell size must be positive'),
      assert(columns > 0 && rows > 0, 'The grid cannot be empty'),
      assert(
        maxClearanceCells > 0 && maxClearanceCells * clearanceScale <= 0xFFFF,
        'The maximum clearance must be between 1 and 8191 cells',
      ) {
    setAreaCosts(areaCosts);
  }

  /// Loads a grid saved with [toBytes].
  ///
  /// Throws a [FormatException] when the [bytes] are not a grid saved by a
  /// compatible version of this package.
  factory NavigationGrid.fromBytes(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    if (bytes.length < _headerSize ||
        data.getUint32(0, Endian.little) != _magic) {
      throw const FormatException('Not a navigation grid');
    }
    var offset = 4;
    int readUint32() {
      final value = data.getUint32(offset, Endian.little);
      offset += 4;
      return value;
    }

    double readFloat64() {
      final value = data.getFloat64(offset, Endian.little);
      offset += 8;
      return value;
    }

    final version = readUint32();
    if (version != _version) {
      throw FormatException('Unsupported navigation grid version: $version');
    }
    final scale = readUint32();
    if (scale != clearanceScale) {
      throw FormatException(
        'The clearance of the grid is measured in 1/$scale of a cell, but '
        'only 1/$clearanceScale is supported',
      );
    }
    final originX = readFloat64();
    final originY = readFloat64();
    final cellSize = readFloat64();
    final columns = readUint32();
    final rows = readUint32();
    final maxClearanceCells = readUint32();
    final maxSnapDistance = readFloat64();
    // The constructor only checks these with asserts, which don't run in
    // release builds.
    if (!originX.isFinite || !originY.isFinite) {
      throw const FormatException(
        'The origin of the navigation grid is not finite',
      );
    }
    if (!cellSize.isFinite || cellSize <= 0) {
      throw const FormatException(
        'The cell size of the navigation grid is not positive',
      );
    }
    if (columns == 0 || rows == 0) {
      throw const FormatException('The navigation grid has no cells');
    }
    if (maxClearanceCells == 0 || maxClearanceCells * clearanceScale > 0xFFFF) {
      throw const FormatException(
        'The maximum clearance of the navigation grid is not between 1 and '
        '8191 cells',
      );
    }
    if (maxSnapDistance < 0) {
      throw const FormatException(
        'The snap distance of the navigation grid is negative',
      );
    }
    final cellCount = columns * rows;
    if (bytes.length != _headerSize + cellCount * 3) {
      throw const FormatException('The navigation grid is truncated');
    }
    final grid = NavigationGrid(
      origin: Vector2(originX, originY),
      cellSize: cellSize,
      columns: columns,
      rows: rows,
      maxClearanceCells: maxClearanceCells,
      maxSnapDistance: maxSnapDistance.isNaN ? null : maxSnapDistance,
    );
    for (var i = 0; i < NavigationArea.count; i++) {
      final cost = data.getFloat32(offset, Endian.little);
      // Written this way so that NaN is not valid either.
      if (!(cost >= 1)) {
        throw FormatException(
          'The cost of the area $i of the navigation grid is less than 1',
        );
      }
      grid.areaCosts[i] = cost;
      offset += 4;
    }
    grid.areas.setRange(0, cellCount, bytes, offset);
    offset += cellCount;
    for (final area in grid.areas) {
      if (!NavigationArea.isWalkable(area) && area != NavigationArea.blocked) {
        throw FormatException(
          'The navigation grid has a cell in the unknown area $area',
        );
      }
    }
    final maxClearance = maxClearanceCells * clearanceScale;
    for (var i = 0; i < cellCount; i++) {
      final clearance = data.getUint16(offset, Endian.little);
      if (clearance > maxClearance) {
        throw const FormatException(
          'The navigation grid has a cell with more than the maximum '
          'clearance',
        );
      }
      grid.clearance[i] = clearance;
      offset += 2;
    }
    return grid;
  }

  /// The first four bytes of a saved grid, which mark it as one.
  static const int _magic = 0x564E4C46;

  /// The version of the format of [toBytes], which changes when it changes.
  static const int _version = 1;

  /// The size of what [toBytes] saves before the cells: the magic number,
  /// the version, the clearance scale, the origin, the cell size, the
  /// columns, the rows, the maximum clearance, the snap distance and the cost
  /// of each area.
  static const int _headerSize =
      4 * 3 + 8 * 3 + 4 * 3 + 8 + 4 * NavigationArea.count;

  /// How many units of [clearance] there are in the size of a cell.
  ///
  /// Clearance is stored as an integer, so a cell is split into this many
  /// units to keep some precision.
  static const int clearanceScale = 8;

  /// The world position of the top-left corner of the grid.
  final Vector2 origin = origin.clone();

  /// The area of each cell, row after row, see [NavigationArea].
  final Uint8List areas = Uint8List(columns * rows);

  /// The straight-line distance from the center of each cell to the closest
  /// point of a blocked cell, in 1/[clearanceScale] of a cell, rounded down.
  ///
  /// The cells just outside of the grid count as blocked, and distances
  /// greater than [maxClearanceCells] are stored as exactly that. A blocked
  /// cell has a clearance of 0, and the cells next to it at least half a
  /// cell.
  final Uint16List clearance = Uint16List(columns * rows);

  /// The cost of walking over a cell of each area, compared to the
  /// [NavigationArea.walkable] area, which is never less than 1.
  final Float32List areaCosts = Float32List(NavigationArea.count)
    ..fillRange(0, NavigationArea.count, 1);

  /// Increases each time that the content of the grid changes, so that the
  /// paths found on it can be found again.
  int revision = 0;

  /// The area of the world that the grid covers.
  Rect get bounds => Rect.fromLTWH(
    origin.x,
    origin.y,
    columns * cellSize,
    rows * cellSize,
  );

  /// Sets the cost of the given areas, the ones that are not given keep
  /// their cost.
  void setAreaCosts(Map<int, double> costs) {
    for (final MapEntry(key: area, value: cost) in costs.entries) {
      assert(NavigationArea.isWalkable(area), 'Not a walkable area: $area');
      assert(cost >= 1, 'The cost of an area must be at least 1');
      areaCosts[area] = cost;
    }
    revision++;
  }

  @override
  int get nodeCount => columns * rows;

  @override
  int get maxNeighbors => 8;

  /// The index of the cell at column [x] and row [y].
  int indexOf(int x, int y) => y * columns + x;

  /// The column of the cell with the given [index].
  int columnOf(int index) => index % columns;

  /// The row of the cell with the given [index].
  int rowOf(int index) => index ~/ columns;

  /// Whether there is a cell at column [x] and row [y].
  bool contains(int x, int y) => x >= 0 && y >= 0 && x < columns && y < rows;

  /// The index of the cell under the world [position], or null when it is
  /// outside of the grid.
  int? cellAt(Vector2 position) {
    final x = ((position.x - origin.x) / cellSize).floor();
    final y = ((position.y - origin.y) / cellSize).floor();
    return contains(x, y) ? indexOf(x, y) : null;
  }

  /// The world rectangle of the cell with the given [index].
  Rect cellRect(int index) => Rect.fromLTWH(
    origin.x + columnOf(index) * cellSize,
    origin.y + rowOf(index) * cellSize,
    cellSize,
    cellSize,
  );

  /// The radius of the largest agent that fits on the cell with the given
  /// [index] when it stands on the center of the cell, in world units. It is
  /// 0 when the cell is blocked.
  double clearanceOf(int index) => clearance[index] / clearanceScale * cellSize;

  /// The radius of the largest agent that can walk on the grid, in world
  /// units.
  ///
  /// Clearance is never more than [maxClearanceCells], so even a cell far
  /// from all obstacles doesn't fit a bigger agent.
  double get maxAgentRadius => maxClearanceCells * cellSize;

  /// The [clearance] that a cell needs for an agent of the given
  /// [agentType] to fit on it.
  ///
  /// It is at least 1, since blocked cells have a clearance of 0, so that
  /// even an agent that is only a point never walks on them.
  int requiredClearance(NavigationAgentType agentType) {
    assert(
      agentType.radius <= maxAgentRadius,
      'The agent radius ${agentType.radius} is greater than the largest '
      'radius that fits on the grid, $maxAgentRadius',
    );
    return max(1, (agentType.radius / cellSize * clearanceScale).ceil());
  }

  @override
  bool isWalkable(int node, NavigationAgentType agentType) =>
      _isWalkable(node, agentType, requiredClearance(agentType));

  bool _isWalkable(int node, NavigationAgentType agentType, int minClearance) =>
      clearance[node] >= minClearance && agentType.canWalkOn(areas[node]);

  static const List<int> _dx = [1, 0, -1, 0, 1, -1, -1, 1];
  static const List<int> _dy = [0, 1, 0, -1, 1, 1, -1, -1];

  @override
  int neighbors(
    int node,
    NavigationAgentType agentType,
    Int32List outNodes,
    Float64List outCosts,
  ) {
    final minClearance = requiredClearance(agentType);
    final x = columnOf(node);
    final y = rowOf(node);
    var count = 0;
    // The sides come first, so that the corners can check whether they cut
    // through a cell that is not walkable.
    var walkableSides = 0;
    for (var i = 0; i < 8; i++) {
      final nx = x + _dx[i];
      final ny = y + _dy[i];
      if (!contains(nx, ny)) {
        continue;
      }
      final neighbor = indexOf(nx, ny);
      if (i >= 4) {
        final sideX = 1 << (_dx[i] == 1 ? 0 : 2);
        final sideY = 1 << (_dy[i] == 1 ? 1 : 3);
        if (walkableSides & sideX == 0 || walkableSides & sideY == 0) {
          continue;
        }
      }
      if (!_isWalkable(neighbor, agentType, minClearance)) {
        continue;
      }
      if (i < 4) {
        walkableSides |= 1 << i;
      }
      outNodes[count] = neighbor;
      outCosts[count] =
          (i < 4 ? cellSize : cellSize * sqrt2) * areaCosts[areas[neighbor]];
      count++;
    }
    return count;
  }

  @override
  double heuristic(int from, int to) {
    final dx = (columnOf(from) - columnOf(to)).abs();
    final dy = (rowOf(from) - rowOf(to)).abs();
    // The octile distance, which is exact when there are no obstacles. It is
    // consistent, since it never grows by more than the length of a step,
    // and a step costs at least its length, as area costs are at least 1.
    return (max(dx, dy) + (sqrt2 - 1) * min(dx, dy)) * cellSize;
  }

  @override
  int? nodeAt(Vector2 position, NavigationAgentType agentType) {
    final minClearance = requiredClearance(agentType);
    final gx = (position.x - origin.x) / cellSize;
    final gy = (position.y - origin.y) / cellSize;
    final cx = gx.floor().clamp(0, columns - 1);
    final cy = gy.floor().clamp(0, rows - 1);
    final maxDistance = (maxSnapDistance ?? cellSize * 4) / cellSize;
    final outside = max(
      max(-gx, gx - columns),
      max(-gy, gy - rows),
    );
    if (outside > maxDistance) {
      return null;
    }
    // Look in rings of cells around the closest cell, stopping once the
    // rings are further away than the closest walkable cell found so far.
    int? best;
    var bestDistance = double.infinity;
    final maxRing = maxDistance.ceil() + 1;
    for (var ring = 0; ring <= maxRing; ring++) {
      if (ring - 1 > sqrt(bestDistance)) {
        break;
      }
      for (var y = cy - ring; y <= cy + ring; y++) {
        final isEdgeRow = y == cy - ring || y == cy + ring;
        for (var x = cx - ring; x <= cx + ring; x += isEdgeRow ? 1 : 2 * ring) {
          if (!contains(x, y)) {
            continue;
          }
          final node = indexOf(x, y);
          if (!_isWalkable(node, agentType, minClearance)) {
            continue;
          }
          final dx = x + 0.5 - gx;
          final dy = y + 0.5 - gy;
          final distance = dx * dx + dy * dy;
          if (distance < bestDistance) {
            bestDistance = distance;
            best = node;
          }
        }
        if (ring == 0) {
          break;
        }
      }
    }
    if (best == null || sqrt(bestDistance) > maxDistance + 0.71) {
      return null;
    }
    return best;
  }

  @override
  Vector2 positionOf(int node, [Vector2? output]) {
    return (output ?? Vector2.zero())..setValues(
      origin.x + (columnOf(node) + 0.5) * cellSize,
      origin.y + (rowOf(node) + 0.5) * cellSize,
    );
  }

  @override
  bool hasLineOfSight(Vector2 from, Vector2 to, NavigationAgentType agentType) {
    return lineCost(from, to, agentType) != null;
  }

  @override
  double? lineCost(Vector2 from, Vector2 to, NavigationAgentType agentType) {
    final minClearance = requiredClearance(agentType);
    bool walkable(int x, int y) =>
        contains(x, y) && _isWalkable(indexOf(x, y), agentType, minClearance);
    double costOf(int x, int y) => areaCosts[areas[indexOf(x, y)]];

    final x0 = (from.x - origin.x) / cellSize;
    final y0 = (from.y - origin.y) / cellSize;
    final x1 = (to.x - origin.x) / cellSize;
    final y1 = (to.y - origin.y) / cellSize;
    final dx = x1 - x0;
    final dy = y1 - y0;
    final radius = agentType.radius / cellSize;

    /// Whether the agent stays clear of the obstacles along the part of the
    /// line in the cell at column [x] and row [y], from [start] to [end]
    /// along the line.
    ///
    /// The clearance of the cell is measured from its center, so it is
    /// enough when the agent is never further from the center than the
    /// clearance minus the radius. Otherwise, near the obstacles, the part
    /// of the line is checked against the blocked cells around it.
    bool isClear(int x, int y, double start, double end) {
      if (radius == 0) {
        return true;
      }
      final ax = x0 + dx * start;
      final ay = y0 + dy * start;
      final bx = x0 + dx * end;
      final by = y0 + dy * end;
      final centerX = x + 0.5;
      final centerY = y + 0.5;
      final furthest = sqrt(
        max(
          _squared(ax - centerX, ay - centerY),
          _squared(bx - centerX, by - centerY),
        ),
      );
      if (clearance[indexOf(x, y)] / clearanceScale - furthest >= radius) {
        return true;
      }
      // The cells just outside of the grid count as blocked.
      final left = max(-1, (min(ax, bx) - radius).floor());
      final right = min(columns, (max(ax, bx) + radius).floor());
      final top = max(-1, (min(ay, by) - radius).floor());
      final bottom = min(rows, (max(ay, by) + radius).floor());
      for (var row = top; row <= bottom; row++) {
        for (var column = left; column <= right; column++) {
          if (contains(column, row) &&
              areas[indexOf(column, row)] != NavigationArea.blocked) {
            continue;
          }
          if (_segmentToCellSquared(ax, ay, bx, by, column, row) <
              radius * radius) {
            return false;
          }
        }
      }
      return true;
    }

    var x = x0.floor();
    var y = y0.floor();
    final endX = x1.floor();
    final endY = y1.floor();
    if (!walkable(x, y)) {
      return null;
    }
    final length = from.distanceTo(to);
    var cost = 0.0;
    // How far along the line the cell that it is in started.
    var cellStart = 0.0;
    final stepX = dx > 0 ? 1 : (dx < 0 ? -1 : 0);
    final stepY = dy > 0 ? 1 : (dy < 0 ? -1 : 0);
    // How far along the line the next vertical and horizontal cell edges
    // are, and how far apart they are, from 0 at the start to 1 at the end.
    final deltaX = stepX == 0 ? double.infinity : 1 / dx.abs();
    final deltaY = stepY == 0 ? double.infinity : 1 / dy.abs();
    var nextX = stepX == 0
        ? double.infinity
        : (stepX > 0 ? x + 1 - x0 : x0 - x) * deltaX;
    var nextY = stepY == 0
        ? double.infinity
        : (stepY > 0 ? y + 1 - y0 : y0 - y) * deltaY;
    const epsilon = 1e-9;
    var steps = (endX - x).abs() + (endY - y).abs();
    while (steps > 0 && (x != endX || y != endY)) {
      final cellEnd = min(nextX, nextY);
      if (!isClear(x, y, cellStart, cellEnd)) {
        return null;
      }
      cost += (cellEnd - cellStart) * length * costOf(x, y);
      cellStart = cellEnd;
      if ((nextX - nextY).abs() < epsilon) {
        // The line goes through a corner, so it touches both cells on its
        // sides, which have to be walkable as well.
        if (!walkable(x + stepX, y) || !walkable(x, y + stepY)) {
          return null;
        }
        x += stepX;
        y += stepY;
        nextX += deltaX;
        nextY += deltaY;
        steps -= 2;
      } else if (nextX < nextY) {
        x += stepX;
        nextX += deltaX;
        steps--;
      } else {
        y += stepY;
        nextY += deltaY;
        steps--;
      }
      if (!walkable(x, y)) {
        return null;
      }
    }
    if (!isClear(x, y, min(cellStart, 1), 1)) {
      return null;
    }
    return cost + max(0, 1 - cellStart) * length * costOf(x, y);
  }

  static double _squared(double x, double y) => x * x + y * y;

  /// The squared distance from the segment from ([ax], [ay]) to ([bx], [by])
  /// to the cell at [column] and [row], all in cells from the [origin].
  ///
  /// It is 0 when the segment goes through the cell. Otherwise, the closest
  /// points are an end of the segment, or a corner of the cell.
  static double _segmentToCellSquared(
    double ax,
    double ay,
    double bx,
    double by,
    int column,
    int row,
  ) {
    final left = column.toDouble();
    final top = row.toDouble();
    final right = left + 1;
    final bottom = top + 1;
    // Clips the segment to the cell, to know whether it goes through it.
    var enter = 0.0;
    var exit = 1.0;
    bool clip(double direction, double distance) {
      if (direction == 0) {
        return distance >= 0;
      }
      final t = distance / direction;
      if (direction < 0) {
        enter = max(enter, t);
      } else {
        exit = min(exit, t);
      }
      return enter <= exit;
    }

    final dx = bx - ax;
    final dy = by - ay;
    if (clip(-dx, ax - left) &&
        clip(dx, right - ax) &&
        clip(-dy, ay - top) &&
        clip(dy, bottom - ay)) {
      return 0;
    }
    double toCell(double x, double y) => _squared(
      max(0, max(left - x, x - right)),
      max(0, max(top - y, y - bottom)),
    );
    final lengthSquared = dx * dx + dy * dy;
    double toSegment(double x, double y) {
      final t = lengthSquared == 0
          ? 0.0
          : (((x - ax) * dx + (y - ay) * dy) / lengthSquared).clamp(0.0, 1.0);
      return _squared(ax + dx * t - x, ay + dy * t - y);
    }

    return min(
      min(toCell(ax, ay), toCell(bx, by)),
      min(
        min(toSegment(left, top), toSegment(right, top)),
        min(toSegment(left, bottom), toSegment(right, bottom)),
      ),
    );
  }

  /// Saves the grid into bytes that [NavigationGrid.fromBytes] can load, for
  /// example to bake a level ahead of time and ship the result as an asset.
  ///
  /// Everything but the [revision] is saved.
  Uint8List toBytes() {
    final cellCount = columns * rows;
    final bytes = Uint8List(_headerSize + cellCount * 3);
    final data = ByteData.sublistView(bytes);
    var offset = 0;
    void writeUint32(int value) {
      data.setUint32(offset, value, Endian.little);
      offset += 4;
    }

    void writeFloat64(double value) {
      data.setFloat64(offset, value, Endian.little);
      offset += 8;
    }

    writeUint32(_magic);
    writeUint32(_version);
    writeUint32(clearanceScale);
    writeFloat64(origin.x);
    writeFloat64(origin.y);
    writeFloat64(cellSize);
    writeUint32(columns);
    writeUint32(rows);
    writeUint32(maxClearanceCells);
    writeFloat64(maxSnapDistance ?? double.nan);
    for (var i = 0; i < NavigationArea.count; i++) {
      data.setFloat32(offset, areaCosts[i], Endian.little);
      offset += 4;
    }
    bytes.setRange(offset, offset + cellCount, areas);
    offset += cellCount;
    for (var i = 0; i < cellCount; i++) {
      data.setUint16(offset, clearance[i], Endian.little);
      offset += 2;
    }
    return bytes;
  }
}
