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
    /// from the center of the cell to the closest point of each blocked cell
    /// and of the edges of the grid.
    List<int> bruteForceClearance(NavigationGrid grid) {
      const scale = NavigationGrid.clearanceScale;
      final blocked = [
        for (var i = 0; i < grid.nodeCount; i++)
          if (grid.areas[i] == NavigationArea.blocked) i,
      ];
      // How far the center of a cell is from the closest point of a cell
      // that is [cells] columns (or rows) away.
      double gap(int cells) => max(0, cells.abs() - 0.5);
      return [
        for (var y = 0; y < grid.rows; y++)
          for (var x = 0; x < grid.columns; x++)
            () {
              final toEdge =
                  min(
                    min(x + 1, grid.columns - x),
                    min(y + 1, grid.rows - y),
                  ) -
                  0.5;
              var squared = toEdge * toEdge;
              for (final cell in blocked) {
                final dx = gap(grid.columnOf(cell) - x);
                final dy = gap(grid.rowOf(cell) - y);
                squared = min(squared, dx * dx + dy * dy);
              }
              final distance = (sqrt(squared) * scale).floor();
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
      // it, off the axes, where an approximate distance would be wrong.
      // The edges of the grid are all further than that from the cell.
      final grid = gridFromText([
        for (var y = 0; y < 40; y++)
          [
            for (var x = 0; x < 40; x++)
              if ((x, y) == (15, 15)) '#' else '.',
          ].join(),
      ]);
      final clearance = grid.clearance[grid.indexOf(25, 19)];
      // The closest corner of the obstacle is 9.5 columns and 3.5 rows away:
      // sqrt(9.5^2 + 3.5^2) = 10.12 cells, rounded down to 1/8 of a cell.
      expect(clearance, (sqrt(102.5) * NavigationGrid.clearanceScale).floor());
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

    group('rebake', () {
      /// Random obstacles and areas in a 40x40 world.
      List<NavigationShape> randomShapes(Random random, int count) => [
        for (var i = 0; i < count; i++)
          if (random.nextBool())
            NavigationCircle(
              Vector2(random.nextDouble() * 40, random.nextDouble() * 40),
              random.nextDouble() * 3,
              area: random.nextInt(4) == 0 ? 2 : NavigationArea.blocked,
            )
          else
            NavigationPolygon.rect(
              Rect.fromLTWH(
                random.nextDouble() * 40,
                random.nextDouble() * 40,
                random.nextDouble() * 5,
                random.nextDouble() * 5,
              ),
              area: random.nextInt(3) == 0 ? 2 : NavigationArea.blocked,
            ),
      ];

      NavigationGrid bakeAll(
        List<NavigationShape> shapes, {
        required int maxClearanceCells,
      }) {
        return NavigationBaker.bakeGrid(
          bounds: const Rect.fromLTWH(0, 0, 40, 40),
          cellSize: 1,
          shapes: shapes,
          maxClearanceCells: maxClearanceCells,
        );
      }

      test('gives the same result as baking it all', () {
        for (final (seed, maxClearanceCells) in [(42, 6), (7, 3), (3, 32)]) {
          final random = Random(seed);
          final shapes = randomShapes(random, 30);
          final grid = bakeAll(
            shapes.sublist(0, 20),
            maxClearanceCells: maxClearanceCells,
          );
          final revision = grid.revision;

          // Adding shapes needs a rebake of where they are.
          for (final shape in shapes.sublist(20)) {
            NavigationBaker.rebake(grid, shape.bounds, shapes);
          }
          // Removing a shape needs a rebake of where it was.
          final removed = shapes.removeAt(3);
          NavigationBaker.rebake(grid, removed.bounds, shapes);

          final expected = bakeAll(
            shapes,
            maxClearanceCells: maxClearanceCells,
          );
          expect(grid.revision, greaterThan(revision));
          expect(grid.areas, expected.areas, reason: 'seed $seed');
          expect(grid.clearance, expected.clearance, reason: 'seed $seed');
        }
      });

      test('follows a shape that moves', () {
        final shapes = randomShapes(Random(9), 15);
        final grid = bakeAll(shapes, maxClearanceCells: 5);
        var box = const Rect.fromLTWH(2, 2, 4, 3);
        shapes.add(NavigationPolygon.rect(box));
        NavigationBaker.rebake(grid, box, shapes);
        for (var step = 0; step < 8; step++) {
          final moved = box.translate(3.7, 2.3);
          shapes
            ..removeLast()
            ..add(NavigationPolygon.rect(moved));
          // Where it was, and where it is now.
          NavigationBaker.rebake(grid, box.expandToInclude(moved), shapes);
          box = moved;
        }
        final expected = bakeAll(shapes, maxClearanceCells: 5);
        expect(grid.areas, expected.areas);
        expect(grid.clearance, expected.clearance);
      });

      test('works at the edges of the grid', () {
        final grid = bakeAll(const [], maxClearanceCells: 4);
        final shapes = [
          NavigationPolygon.rect(const Rect.fromLTWH(-3, -3, 5, 5)),
          NavigationCircle(Vector2(40, 20), 2.5),
        ];
        for (final shape in shapes) {
          NavigationBaker.rebake(grid, shape.bounds, shapes);
        }
        final expected = bakeAll(shapes, maxClearanceCells: 4);
        expect(grid.areas, expected.areas);
        expect(grid.clearance, expected.clearance);
      });

      test('does nothing outside of the grid', () {
        final grid = bakeAll(randomShapes(Random(1), 10), maxClearanceCells: 4);
        final areas = [...grid.areas];
        final clearance = [...grid.clearance];
        final revision = grid.revision;
        NavigationBaker.rebake(grid, const Rect.fromLTWH(50, 50, 10, 10), [
          NavigationPolygon.rect(const Rect.fromLTWH(50, 50, 10, 10)),
        ]);
        expect(grid.areas, areas);
        expect(grid.clearance, clearance);
        expect(grid.revision, revision);
      });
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
