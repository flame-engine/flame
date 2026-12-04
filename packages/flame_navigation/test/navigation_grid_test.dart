import 'dart:math';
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

    test('never lets an agent overlap an obstacle next to it diagonally', () {
      // A tiny obstacle near the corner of the cell at (4, 4). The closest
      // point of that cell is about 0.71 from the center of the cell at
      // (3, 3), less than the distance between the centers minus half a cell.
      final grid = NavigationBaker.bakeGrid(
        bounds: const Rect.fromLTWH(0, 0, 8, 8),
        cellSize: 1,
        shapes: [NavigationCircle(Vector2(4.01, 4.01), 0.001)],
      );
      final cell = grid.indexOf(3, 3);
      expect(grid.clearanceOf(cell), lessThanOrEqualTo(sqrt1_2));
      expect(
        grid.isWalkable(cell, const NavigationAgentType(radius: 0.85)),
        isFalse,
      );
      expect(
        grid.isWalkable(cell, const NavigationAgentType(radius: 0.6)),
        isTrue,
      );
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
      // The middle cell is 4.5 cells from the edges, more than the maximum
      // clearance, so it is treated as being 2 cells away.
      final grid = gridFromText(
        List.filled(9, '.........'),
        maxClearanceCells: 2,
      );
      final center = grid.indexOf(4, 4);
      expect(grid.clearance[center], 2 * NavigationGrid.clearanceScale);
      expect(grid.maxAgentRadius, 2);
      expect(
        grid.isWalkable(center, const NavigationAgentType(radius: 2)),
        isTrue,
      );
      expect(
        () => grid.isWalkable(center, const NavigationAgentType(radius: 2.1)),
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

    test('adds up the cost of the areas along a line', () {
      final grid = gridFromText(
        [
          '......',
          '..11..',
          '..#...',
        ],
        areaCosts: {1: 3},
      );
      const agent = NavigationAgentType.point;
      // 5 cells long, all on the floor.
      expect(
        grid.lineCost(Vector2(0.5, 0.5), Vector2(5.5, 0.5), agent),
        closeTo(5, 1e-9),
      );
      // 3 cells on the floor and 2 that cost 3 each.
      expect(
        grid.lineCost(Vector2(0.5, 1.5), Vector2(5.5, 1.5), agent),
        closeTo(9, 1e-9),
      );
      // The diagonal of 1 floor cell and 1 cell that costs 3.
      expect(
        grid.lineCost(Vector2(2, 0), Vector2(4, 2), agent),
        closeTo(sqrt2 * 4, 1e-9),
      );
      expect(
        grid.lineCost(Vector2(0.5, 2.5), Vector2(5.5, 2.5), agent),
        isNull,
      );
    });

    test('keeps the whole agent clear of obstacles along a line', () {
      final grid = gridFromText([
        '.....',
        '..#..',
        '.....',
        '.....',
      ]);
      const agent = NavigationAgentType(radius: 0.4);
      // The center of the cell at (1, 1) is 0.5 from the blocked cell, but a
      // line near its right edge passes only 0.1 from it.
      expect(
        grid.hasLineOfSight(Vector2(1.9, 1.1), Vector2(1.9, 1.9), agent),
        isFalse,
      );
      expect(
        grid.hasLineOfSight(Vector2(1.5, 1.1), Vector2(1.5, 1.9), agent),
        isTrue,
      );
    });

    test('lets an agent walk down a corridor that it just fits in', () {
      final grid = gridFromText([
        '######',
        '......',
        '######',
      ]);
      const agent = NavigationAgentType(radius: 0.5);
      expect(
        grid.hasLineOfSight(Vector2(0.5, 1.5), Vector2(5.5, 1.5), agent),
        isTrue,
      );
      expect(
        grid.hasLineOfSight(Vector2(0.5, 1.4), Vector2(5.5, 1.4), agent),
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
    group('saved as bytes', () {
      NavigationGrid bake({double? maxSnapDistance}) {
        final random = Random(1);
        return NavigationBaker.bakeGrid(
          bounds: const Rect.fromLTWH(5, -3, 34, 26),
          cellSize: 2,
          maxClearanceCells: 6,
          maxSnapDistance: maxSnapDistance,
          areaCosts: {3: 2.5},
          shapes: [
            for (var i = 0; i < 12; i++)
              NavigationPolygon.rect(
                Rect.fromLTWH(
                  5 + random.nextDouble() * 30,
                  -3 + random.nextDouble() * 22,
                  1 + random.nextDouble() * 6,
                  1 + random.nextDouble() * 6,
                ),
                area: i.isEven ? NavigationArea.blocked : 3,
              ),
          ],
        );
      }

      void expectSame(NavigationGrid loaded, NavigationGrid grid) {
        expect(loaded.origin, grid.origin);
        expect(loaded.cellSize, grid.cellSize);
        expect((loaded.columns, loaded.rows), (grid.columns, grid.rows));
        expect(loaded.maxClearanceCells, grid.maxClearanceCells);
        expect(loaded.maxSnapDistance, grid.maxSnapDistance);
        expect(loaded.areaCosts, grid.areaCosts);
        expect(loaded.areas, grid.areas);
        expect(loaded.clearance, grid.clearance);
      }

      test('loads the grid that was saved', () {
        final grid = bake(maxSnapDistance: 7);
        expect(grid.areas, contains(NavigationArea.blocked));
        expect(grid.areas, contains(3));
        expectSame(NavigationGrid.fromBytes(grid.toBytes()), grid);

        final withoutSnapDistance = bake();
        expectSame(
          NavigationGrid.fromBytes(withoutSnapDistance.toBytes()),
          withoutSnapDistance,
        );
      });

      test('finds the same paths once loaded', () {
        final grid = bake();
        final loaded = NavigationGrid.fromBytes(grid.toBytes());
        const agent = NavigationAgentType(radius: 1);
        final from = Vector2(6, -2);
        final to = Vector2(38, 22);
        expect(
          AStar().findPath(loaded, from, to, agentType: agent).waypoints,
          AStar().findPath(grid, from, to, agentType: agent).waypoints,
        );
      });

      test('does not load what is not a saved grid', () {
        final bytes = bake().toBytes();
        expect(
          () => NavigationGrid.fromBytes(Uint8List(16)),
          throwsFormatException,
        );
        expect(
          () => NavigationGrid.fromBytes(Uint8List.sublistView(bytes, 0, 2)),
          throwsFormatException,
        );
        expect(
          () => NavigationGrid.fromBytes(
            Uint8List.sublistView(bytes, 0, bytes.length - 1),
          ),
          throwsFormatException,
        );

        ByteData.sublistView(bytes).setUint32(4, 99, Endian.little);
        expect(() => NavigationGrid.fromBytes(bytes), throwsFormatException);
      });

      test('does not load a grid with an invalid header', () {
        Uint8List changed(void Function(ByteData data) change) {
          final bytes = bake().toBytes();
          change(ByteData.sublistView(bytes));
          return bytes;
        }

        final invalid = [
          // The cell size, the maximum clearance and the cost of area 0.
          changed((data) => data.setFloat64(28, 0, Endian.little)),
          changed((data) => data.setFloat64(28, double.nan, Endian.little)),
          changed((data) => data.setUint32(44, 0, Endian.little)),
          changed((data) => data.setUint32(44, 9000, Endian.little)),
          changed((data) => data.setFloat64(48, -1, Endian.little)),
          changed((data) => data.setFloat32(56, 0.5, Endian.little)),
        ];
        for (final bytes in invalid) {
          expect(() => NavigationGrid.fromBytes(bytes), throwsFormatException);
        }

        // An empty grid has only the header, so its size is right.
        final grid = bake();
        final empty = changed((data) => data.setUint32(36, 0, Endian.little));
        final header = empty.length - grid.columns * grid.rows * 3;
        expect(
          () =>
              NavigationGrid.fromBytes(Uint8List.sublistView(empty, 0, header)),
          throwsFormatException,
        );
      });

      test('does not load a grid with invalid cells', () {
        final grid = bake();
        final cellCount = grid.columns * grid.rows;
        final areas = grid.toBytes().length - cellCount * 3;
        final clearances = areas + cellCount;

        final unknownArea = grid.toBytes()..[areas] = NavigationArea.count;
        expect(
          () => NavigationGrid.fromBytes(unknownArea),
          throwsFormatException,
        );

        final tooMuchClearance = grid.toBytes();
        ByteData.sublistView(tooMuchClearance).setUint16(
          clearances,
          grid.maxClearanceCells * NavigationGrid.clearanceScale + 1,
          Endian.little,
        );
        expect(
          () => NavigationGrid.fromBytes(tooMuchClearance),
          throwsFormatException,
        );
      });

      test('does not load a grid with another clearance scale', () {
        final bytes = bake().toBytes();
        ByteData.sublistView(bytes).setUint32(8, 5, Endian.little);
        expect(() => NavigationGrid.fromBytes(bytes), throwsFormatException);
      });
    });
  });
}
