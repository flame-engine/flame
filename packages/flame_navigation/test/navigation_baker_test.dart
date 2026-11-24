import 'dart:math';

import 'package:flame/extensions.dart';
import 'package:flame_navigation/flame_navigation.dart';
import 'package:test/test.dart';

import 'navigation_test_helpers.dart';

void main() {
  group('NavigationBaker', () {
    NavigationGrid bake(List<NavigationShape> shapes, {double size = 8}) {
      return NavigationBaker.bakeGrid(
        bounds: Rect.fromLTWH(0, 0, size, size),
        cellSize: 1,
        shapes: shapes,
      );
    }

    /// The clearance of each cell of the [grid], measured by brute force
    /// from its blocked cells and its edges.
    List<int> bruteForceClearance(NavigationGrid grid) {
      const scale = NavigationGrid.clearanceScale;
      final blocked = [
        for (var i = 0; i < grid.nodeCount; i++)
          if (grid.areas[i] == NavigationArea.blocked) i,
      ];
      return [
        for (var y = 0; y < grid.rows; y++)
          for (var x = 0; x < grid.columns; x++)
            () {
              final toEdge = min(
                min(x + 1, grid.columns - x),
                min(y + 1, grid.rows - y),
              );
              var squared = toEdge * toEdge;
              for (final cell in blocked) {
                final dx = grid.columnOf(cell) - x;
                final dy = grid.rowOf(cell) - y;
                squared = min(squared, dx * dx + dy * dy);
              }
              final distance = sqrt(squared * scale * scale).floor();
              return min(distance, grid.maxClearanceCells * scale);
            }(),
      ];
    }

    test('covers the bounds with cells', () {
      final grid = NavigationBaker.bakeGrid(
        bounds: const Rect.fromLTWH(-10, 20, 25, 8),
        cellSize: 4,
        shapes: const [],
      );
      expect(grid.origin, Vector2(-10, 20));
      expect((grid.columns, grid.rows), (7, 2));
    });

    test('blocks exactly the cells of an aligned rectangle', () {
      final grid = bake([
        NavigationPolygon.rect(const Rect.fromLTWH(2, 1, 3, 2)),
      ]);
      expect(gridToText(grid), [
        '........',
        '..###...',
        '..###...',
        '........',
        '........',
        '........',
        '........',
        '........',
      ]);
    });

    test('blocks the cells that an obstacle covers partly', () {
      final grid = bake([
        NavigationPolygon.rect(const Rect.fromLTWH(2.9, 1.1, 0.2, 0.2)),
      ]);
      expect(gridToText(grid)[1], '..##....');
      expect(gridToText(grid).where((row) => row.contains('#')), hasLength(1));
    });

    test('fills concave polygons', () {
      // A "U" shape, open at the top.
      final grid = bake([
        NavigationPolygon([
          Vector2(1, 1),
          Vector2(2, 1),
          Vector2(2, 5),
          Vector2(5, 5),
          Vector2(5, 1),
          Vector2(6, 1),
          Vector2(6, 6),
          Vector2(1, 6),
        ]),
      ]);
      expect(gridToText(grid), [
        '........',
        '.#...#..',
        '.#...#..',
        '.#...#..',
        '.#...#..',
        '.#####..',
        '........',
        '........',
      ]);
    });

    test('blocks the cells that a circle overlaps', () {
      final grid = bake([NavigationCircle(Vector2(4, 4), 1.3)]);
      expect(gridToText(grid), [
        '........',
        '........',
        '...##...',
        '..####..',
        '..####..',
        '...##...',
        '........',
        '........',
      ]);
    });

    test('areas use the cell centers and obstacles win over them', () {
      final grid = bake([
        NavigationPolygon.rect(const Rect.fromLTWH(0, 0, 4, 2.4), area: 3),
        NavigationPolygon.rect(const Rect.fromLTWH(1, 0, 1, 1)),
        NavigationCircle(Vector2(6, 6), 1, area: 5),
      ]);
      expect(gridToText(grid), [
        '3#33....',
        '3333....',
        '........',
        '........',
        '........',
        '.....55.',
        '.....55.',
        '........',
      ]);
    });

    test('does not shift areas whose edges go through cell centers', () {
      // Every side of the rectangle goes through the centers of a row or a
      // column of cells, which are not inside of it.
      final grid = bake([
        NavigationPolygon.rect(
          const Rect.fromLTRB(0.5, 0.5, 4.5, 3.5),
          area: 3,
        ),
      ]);
      expect(gridToText(grid), [
        '........',
        '.333....',
        '.333....',
        '........',
        '........',
        '........',
        '........',
        '........',
      ]);
    });

    test('marks the same cells on each side of a symmetric area', () {
      // The corners of the diamond are on the centers of cells.
      final grid = bake([
        NavigationPolygon([
          Vector2(3.5, 0.5),
          Vector2(6.5, 3.5),
          Vector2(3.5, 6.5),
          Vector2(0.5, 3.5),
        ], area: 3),
      ]);
      expect(gridToText(grid), [
        '........',
        '...3....',
        '..333...',
        '.33333..',
        '..333...',
        '...3....',
        '........',
        '........',
      ]);
    });

    test('sets the costs of the areas', () {
      final grid = NavigationBaker.bakeGrid(
        bounds: const Rect.fromLTWH(0, 0, 4, 4),
        cellSize: 1,
        shapes: const [],
        areaCosts: {2: 3.5},
      );
      expect(grid.areaCosts[NavigationArea.walkable], 1);
      expect(grid.areaCosts[2], 3.5);
    });

    test('measures the straight-line distance to the closest blocked cell', () {
      // An obstacle at (15, 15), and a cell 10 columns and 4 rows away from
      // it, where an approximate (chamfer) distance would say 11.6 cells.
      // The edges of the grid are all further than that from the cell.
      final grid = gridFromText([
        for (var y = 0; y < 40; y++)
          [
            for (var x = 0; x < 40; x++)
              if ((x, y) == (15, 15)) '#' else '.',
          ].join(),
      ]);
      final clearance = grid.clearance[grid.indexOf(25, 19)];
      // sqrt(10^2 + 4^2) = 10.77 cells, rounded down to 1/8 of a cell.
      expect(clearance, (sqrt(116) * NavigationGrid.clearanceScale).floor());
    });

    test('measures the same clearance as brute force', () {
      final random = Random(7);
      for (final maxClearanceCells in [2, 5, 32]) {
        final grid = gridFromText(
          [
            for (var y = 0; y < 23; y++)
              [
                for (var x = 0; x < 31; x++)
                  if (random.nextInt(12) == 0) '#' else '.',
              ].join(),
          ],
          maxClearanceCells: maxClearanceCells,
        );
        expect(grid.clearance, bruteForceClearance(grid));
      }
    });

    test('counts the edges of the grid as blocked', () {
      final grid = gridFromText(['.....', '.....', '.....']);
      expect(grid.clearance, bruteForceClearance(grid));
      expect(grid.clearanceOf(grid.indexOf(0, 1)), 0.5);
      expect(grid.clearanceOf(grid.indexOf(2, 1)), 1.5);
    });

    test('collects the shapes of all the sources', () {
      final a = NavigationPolygon.rect(const Rect.fromLTWH(0, 0, 1, 1));
      final b = NavigationCircle(Vector2.zero(), 1);
      expect(
        NavigationBaker.collect([
          ShapesNavigationSource([a]),
          ShapesNavigationSource([b]),
        ]),
        [a, b],
      );
    });
  });
}
