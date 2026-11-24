import 'dart:math';
import 'dart:typed_data';

import 'package:flame/extensions.dart';
import 'package:flame_navigation/flame_navigation.dart';
import 'package:test/test.dart';

/// Builds a grid of 1x1 cells from rows of text, where `#` is a blocked cell,
/// a digit is a cell of that area and anything else is walkable.
///
/// The clearance of each cell is measured by brute force, as the distance to
/// the closest blocked cell or to the edge of the grid.
NavigationGrid gridFromText(
  List<String> lines, {
  Map<int, double> areaCosts = const {},
  int maxClearanceCells = 32,
}) {
  final grid = NavigationGrid(
    origin: Vector2.zero(),
    cellSize: 1,
    columns: lines[0].length,
    rows: lines.length,
    maxClearanceCells: maxClearanceCells,
    areaCosts: areaCosts,
  );
  for (var y = 0; y < grid.rows; y++) {
    for (var x = 0; x < grid.columns; x++) {
      grid.areas[grid.indexOf(x, y)] = switch (lines[y][x]) {
        '#' => NavigationArea.blocked,
        final char => int.tryParse(char) ?? NavigationArea.walkable,
      };
    }
  }
  const scale = NavigationGrid.clearanceScale;
  for (var y = 0; y < grid.rows; y++) {
    for (var x = 0; x < grid.columns; x++) {
      final index = grid.indexOf(x, y);
      if (grid.areas[index] == NavigationArea.blocked) {
        continue;
      }
      // The cells just outside of the grid count as blocked.
      final toEdge = min(
        min(x + 1, grid.columns - x),
        min(y + 1, grid.rows - y),
      );
      var squared = toEdge * toEdge;
      for (var by = 0; by < grid.rows; by++) {
        for (var bx = 0; bx < grid.columns; bx++) {
          if (grid.areas[grid.indexOf(bx, by)] == NavigationArea.blocked) {
            final dx = bx - x;
            final dy = by - y;
            squared = min(squared, dx * dx + dy * dy);
          }
        }
      }
      final distance = sqrt(squared * scale * scale).floor();
      grid.clearance[index] = min(distance, grid.maxClearanceCells * scale);
    }
  }
  return grid;
}

void main() {
  group('NavigationGrid', () {
    Set<int> neighborsOf(
      NavigationGrid grid,
      int x,
      int y, [
      NavigationAgentType? agent,
    ]) {
      final nodes = Int32List(8);
      final costs = Float64List(8);
      final count = grid.neighbors(
        grid.indexOf(x, y),
        agent ?? NavigationAgentType.point,
        nodes,
        costs,
      );
      return {for (var i = 0; i < count; i++) nodes[i]};
    }

    test('converts between world positions and cells', () {
      final grid = NavigationGrid(
        origin: Vector2(10, 20),
        cellSize: 2,
        columns: 4,
        rows: 3,
      );
      expect(grid.bounds, const Rect.fromLTWH(10, 20, 8, 6));
      expect(grid.nodeCount, 12);
      expect(grid.cellAt(Vector2(13, 25)), grid.indexOf(1, 2));
      expect(grid.cellAt(Vector2(9.9, 25)), isNull);
      expect(grid.cellAt(Vector2(18, 25)), isNull);
      final index = grid.indexOf(3, 1);
      expect((grid.columnOf(index), grid.rowOf(index)), (3, 1));
      expect(grid.positionOf(index), Vector2(17, 23));
      expect(grid.cellRect(index), const Rect.fromLTWH(16, 22, 2, 2));
    });

    test('has eight neighbors in the open', () {
      final grid = gridFromText(['...', '...', '...']);
      expect(neighborsOf(grid, 1, 1), hasLength(8));
      expect(neighborsOf(grid, 0, 0), {
        grid.indexOf(1, 0),
        grid.indexOf(0, 1),
        grid.indexOf(1, 1),
      });
    });

    test('does not cut corners', () {
      final grid = gridFromText([
        '...',
        '.#.',
        '...',
      ]);
      expect(neighborsOf(grid, 0, 0), {grid.indexOf(1, 0), grid.indexOf(0, 1)});
    });

    test('costs more to walk over expensive areas', () {
      final grid = gridFromText(['.2'], areaCosts: {2: 5});
      final nodes = Int32List(8);
      final costs = Float64List(8);
      grid.neighbors(0, NavigationAgentType.point, nodes, costs);
      expect(costs[0], 5);
    });

    test('keeps agents out of the areas they cannot walk on', () {
      final grid = gridFromText(['.2.']);
      final agent = NavigationAgentType(areaMask: NavigationArea.maskOf([0]));
      expect(grid.isWalkable(1, NavigationAgentType.point), isTrue);
      expect(grid.isWalkable(1, agent), isFalse);
    });

    test('only lets agents where they fit', () {
      final grid = gridFromText([
        '#########',
        '.........',
        '.........',
        '.........',
        '#########',
      ]);
      // The middle row is 1.5 cells from the walls.
      expect(
        grid.isWalkable(
          grid.indexOf(4, 2),
          const NavigationAgentType(radius: 1),
        ),
        isTrue,
      );
      expect(
        grid.isWalkable(
          grid.indexOf(4, 2),
          const NavigationAgentType(radius: 1.6),
        ),
        isFalse,
      );
      expect(
        grid.isWalkable(
          grid.indexOf(4, 1),
          const NavigationAgentType(radius: 1),
        ),
        isFalse,
      );
      expect(grid.clearanceOf(grid.indexOf(4, 2)), closeTo(1.5, 1e-9));
    });

    test('fits agents up to the largest radius in open space', () {
      // The middle cell is 5 cells from the edges, more than the maximum
      // clearance, so it is treated as being 2 cells away.
      final grid = gridFromText(
        List.filled(9, '.........'),
        maxClearanceCells: 2,
      );
      final center = grid.indexOf(4, 4);
      expect(grid.clearance[center], 2 * NavigationGrid.clearanceScale);
      expect(grid.maxAgentRadius, 1.5);
      expect(
        grid.isWalkable(center, const NavigationAgentType(radius: 1.5)),
        isTrue,
      );
      expect(
        () => grid.isWalkable(center, const NavigationAgentType(radius: 1.6)),
        throwsA(isA<AssertionError>()),
      );
    });

    test('finds the closest walkable cell', () {
      final grid = gridFromText([
        '.....',
        '.###.',
        '.###.',
        '.###.',
        '.....',
      ]);
      expect(
        grid.nodeAt(Vector2(2.5, 2.5), NavigationAgentType.point),
        isNotNull,
      );
      final node = grid.nodeAt(Vector2(1.2, 2.5), NavigationAgentType.point)!;
      expect((grid.columnOf(node), grid.rowOf(node)), (0, 2));
      expect(grid.nodeAt(Vector2(-1, 2.5), NavigationAgentType.point), 10);
      expect(grid.nodeAt(Vector2(-50, 2.5), NavigationAgentType.point), isNull);
    });
  });
}
