import 'dart:typed_data';

import 'package:flame/extensions.dart';
import 'package:flame_navigation/flame_navigation.dart';
import 'package:test/test.dart';

import 'navigation_test_helpers.dart';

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

    test('sees through open cells only', () {
      final grid = gridFromText([
        '......',
        '..#...',
        '......',
      ]);
      const agent = NavigationAgentType.point;
      expect(
        grid.hasLineOfSight(Vector2(0.5, 0.5), Vector2(5.5, 0.5), agent),
        isTrue,
      );
      expect(
        grid.hasLineOfSight(Vector2(0.5, 1.5), Vector2(5.5, 1.5), agent),
        isFalse,
      );
      expect(
        grid.hasLineOfSight(Vector2(0.5, 2.5), Vector2(5.5, 0.5), agent),
        isFalse,
      );
      // Going exactly through the corner of the blocked cell is not allowed.
      expect(grid.hasLineOfSight(Vector2(1, 0), Vector2(3, 2), agent), isFalse);
      expect(
        grid.hasLineOfSight(Vector2(3.5, 0.5), Vector2(3.5, 2.5), agent),
        isTrue,
      );
    });

    test('only sees through the cells where the agent fits', () {
      final grid = gridFromText([
        '.........',
        '.........',
        '.........',
        '.........',
        '....#....',
      ]);
      final from = Vector2(1.5, 2.5);
      final to = Vector2(7.5, 2.5);
      // The middle row passes 2 cells above the obstacle.
      expect(
        grid.hasLineOfSight(from, to, const NavigationAgentType(radius: 1)),
        isTrue,
      );
      expect(
        grid.hasLineOfSight(from, to, const NavigationAgentType(radius: 1.6)),
        isFalse,
      );
    });

    test('does not see outside of the grid', () {
      final grid = gridFromText(['...', '...']);
      const agent = NavigationAgentType.point;
      expect(
        grid.hasLineOfSight(Vector2(-1, 0.5), Vector2(2.5, 0.5), agent),
        isFalse,
      );
      expect(
        grid.hasLineOfSight(Vector2(0.5, 0.5), Vector2(4, 0.5), agent),
        isFalse,
      );
    });
  });
}
