import 'dart:math';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:flame/extensions.dart';
import 'package:flame_navigation/flame_navigation.dart';
import 'package:test/test.dart';

import 'navigation_test_helpers.dart';

/// The cost of the cheapest path from [start] to every node, with Dijkstra's
/// algorithm.
List<double> dijkstra(
  NavigationGraph graph,
  int start,
  NavigationAgentType agent,
) {
  final costs = List.filled(graph.nodeCount, double.infinity);
  final nodes = Int32List(graph.maxNeighbors);
  final edgeCosts = Float64List(graph.maxNeighbors);
  final queue = PriorityQueue<(double, int)>((a, b) => a.$1.compareTo(b.$1))
    ..add((0, start));
  costs[start] = 0;
  while (queue.isNotEmpty) {
    final (cost, node) = queue.removeFirst();
    if (cost > costs[node]) {
      continue;
    }
    final count = graph.neighbors(node, agent, nodes, edgeCosts);
    for (var i = 0; i < count; i++) {
      final next = cost + edgeCosts[i];
      if (next < costs[nodes[i]]) {
        costs[nodes[i]] = next;
        queue.add((next, nodes[i]));
      }
    }
  }
  return costs;
}

/// The cost of walking along the [path], which fails the test when two of
/// its nodes in a row are not neighbors.
double pathCost(
  NavigationGraph graph,
  List<int> path,
  NavigationAgentType agent,
) {
  final nodes = Int32List(graph.maxNeighbors);
  final costs = Float64List(graph.maxNeighbors);
  var total = 0.0;
  for (var i = 1; i < path.length; i++) {
    final count = graph.neighbors(path[i - 1], agent, nodes, costs);
    final index = nodes.take(count).toList().indexOf(path[i]);
    expect(index, isNot(-1), reason: 'The path goes between neighbors');
    total += costs[index];
  }
  return total;
}

String _randomCell(Random random) {
  if (random.nextDouble() < 0.25) {
    return '#';
  }
  return random.nextDouble() < 0.2 ? '4' : '.';
}

void main() {
  group('AStar', () {
    test('finds the cheapest paths', () {
      final random = Random(7);
      final aStar = AStar();
      for (var round = 0; round < 20; round++) {
        final grid = gridFromText(
          [
            for (var y = 0; y < 24; y++)
              [
                for (var x = 0; x < 24; x++) _randomCell(random),
              ].join(),
          ],
          areaCosts: {4: 3},
        );
        const agent = NavigationAgentType.point;
        final walkable = [
          for (var i = 0; i < grid.nodeCount; i++)
            if (grid.isWalkable(i, agent)) i,
        ];
        final start = walkable[random.nextInt(walkable.length)];
        final costs = dijkstra(grid, start, agent);
        for (var i = 0; i < 10; i++) {
          final goal = walkable[random.nextInt(walkable.length)];
          final result = aStar.search(grid, start, goal);
          if (costs[goal].isInfinite) {
            expect(result.isComplete, isFalse);
          } else {
            expect(result.isComplete, isTrue);
            expect(result.nodes.first, start);
            expect(result.nodes.last, goal);
            expect(
              pathCost(grid, result.nodes, agent),
              closeTo(costs[goal], 1e-6),
            );
          }
        }
      }
    });

    test('goes around expensive areas when it is cheaper', () {
      final grid = gridFromText(
        [
          '.......',
          '...9...',
          '...9...',
          '...9...',
          '.......',
        ],
        areaCosts: {9: 10},
      );
      final result = AStar().search(
        grid,
        grid.indexOf(0, 2),
        grid.indexOf(6, 2),
      );
      expect(result.isComplete, isTrue);
      for (final node in result.nodes) {
        expect(grid.areas[node], isNot(9));
      }
    });

    test('goes as close as it can when the goal is unreachable', () {
      final grid = gridFromText([
        '.....#...',
        '.....#...',
        '.....#...',
      ]);
      final result = AStar().search(
        grid,
        grid.indexOf(0, 1),
        grid.indexOf(8, 1),
      );
      expect(result.isComplete, isFalse);
      expect(result.nodes.first, grid.indexOf(0, 1));
      expect(grid.columnOf(result.nodes.last), 4);
    });

    test('stops after the maximum number of iterations', () {
      final grid = gridFromText(['.' * 50]);
      final result = AStar().search(grid, 0, 49, maxIterations: 5);
      expect(result.isComplete, isFalse);
      expect(result.nodes.first, 0);
      // It only got a few cells along the way.
      expect(result.nodes.last, lessThanOrEqualTo(6));
    });

    test('finds the start when it is the goal', () {
      final grid = gridFromText(['...']);
      final result = AStar().search(grid, 1, 1);
      expect(result.isComplete, isTrue);
      expect(result.nodes, [1]);
    });

    test('can be reused on graphs of different sizes', () {
      final aStar = AStar();
      final small = gridFromText(['....']);
      final big = gridFromText(['........', '........']);
      expect(aStar.search(small, 0, 3).nodes, [0, 1, 2, 3]);
      expect(aStar.search(big, 0, 7).nodes, hasLength(8));
      expect(aStar.search(small, 3, 0).nodes, [3, 2, 1, 0]);
    });

    test('keeps big agents out of narrow gaps', () {
      final grid = gridFromText([
        '.........',
        '.........',
        '####.####',
        '.........',
        '.........',
      ]);
      final start = grid.indexOf(4, 0);
      final goal = grid.indexOf(4, 4);
      const big = NavigationAgentType(radius: 0.6);
      // A point-sized agent, the default, fits through the gap.
      expect(AStar().search(grid, start, goal).isComplete, isTrue);
      expect(
        AStar().search(grid, start, goal, agentType: big).isComplete,
        isFalse,
      );
    });

    group('findPath', () {
      final grid = gridFromText([
        '..........',
        '..........',
        '....#.....',
        '....#.....',
        '....#.....',
        '..........',
      ]);

      /// Whether an agent can walk along the whole [path] in straight lines.
      void expectWalkable(
        NavigationGrid grid,
        NavigationPath path,
        NavigationAgentType agent,
      ) {
        for (var i = 1; i < path.waypoints.length; i++) {
          expect(
            grid.hasLineOfSight(
              path.waypoints[i - 1],
              path.waypoints[i],
              agent,
            ),
            isTrue,
            reason: 'From ${path.waypoints[i - 1]} to ${path.waypoints[i]}',
          );
        }
      }

      test('starts and ends at the given positions', () {
        final from = Vector2(1.2, 3.3);
        final to = Vector2(8.7, 3.1);
        final path = AStar().findPath(grid, from, to);
        expect(path.status, NavigationPathStatus.complete);
        expect(path.waypoints.first, from);
        expect(path.waypoints.last, to);
        expect(path.waypoints.length, greaterThan(2));
      });

      test('smooths the path with straight lines', () {
        final from = Vector2(0.5, 0.5);
        final to = Vector2(9.5, 0.5);
        final smooth = AStar().findPath(grid, from, to);
        expect(smooth.waypoints, [from, to]);
        final raw = AStar().findPath(grid, from, to, smooth: false);
        expect(raw.waypoints.length, 10);
      });

      test('never cuts through obstacles', () {
        final path = AStar().findPath(
          grid,
          Vector2(1.5, 3.5),
          Vector2(8.5, 3.5),
        );
        expect(path.isComplete, isTrue);
        expectWalkable(grid, path, NavigationAgentType.point);
      });

      test('does not smooth the path through expensive areas', () {
        final grid = gridFromText(
          [
            '..........',
            '..........',
            '...9999...',
            '...9999...',
            '...9999...',
            '..........',
            '..........',
          ],
          areaCosts: {9: 10},
        );
        final path = AStar().findPath(
          grid,
          Vector2(0.5, 3.5),
          Vector2(9.5, 3.5),
        );
        expect(path.isComplete, isTrue);
        for (var i = 1; i < path.waypoints.length; i++) {
          final from = path.waypoints[i - 1];
          final to = path.waypoints[i];
          for (var t = 0.0; t <= 1; t += 0.01) {
            final point = from + (to - from) * t;
            final cell = grid.indexOf(point.x.floor(), point.y.floor());
            expect(grid.areas[cell], isNot(9), reason: 'At $point');
          }
        }
        // It still goes straight on the floor around the expensive area.
        expect(path.waypoints.length, lessThan(8));
      });

      test('keeps big agents away from walls', () {
        final grid = gridFromText([
          '..........',
          '..........',
          '..........',
          '..........',
          '....#.....',
          '....#.....',
          '....#.....',
          '..........',
        ]);
        const agent = NavigationAgentType(radius: 0.9);
        final path = AStar().findPath(
          grid,
          Vector2(1.5, 5.5),
          Vector2(8.5, 5.5),
          agentType: agent,
        );
        expect(path.isComplete, isTrue);
        expectWalkable(grid, path, agent);
        // The row right above the wall is too close to it.
        for (final waypoint in path.waypoints) {
          expect(grid.rowOf(grid.cellAt(waypoint)!), isNot(3));
        }
        // A point-sized agent goes right around the wall instead.
        final short = AStar().findPath(
          grid,
          Vector2(1.5, 5.5),
          Vector2(8.5, 5.5),
        );
        expect(short.length, lessThan(path.length));
      });

      test('goes as close as it can when the target is unreachable', () {
        final grid = gridFromText([
          '.....#...',
          '.....#...',
          '.....#...',
        ]);
        final path = AStar().findPath(grid, Vector2(0.5, 1.5), Vector2(8, 1));
        expect(path.status, NavigationPathStatus.partial);
        // It ends at the center of the closest cell it can reach.
        expect(path.waypoints.last, Vector2(4.5, 1.5));
        expectWalkable(grid, path, NavigationAgentType.point);
      });

      test('is partial when the target is inside of an obstacle', () {
        // The target is in the wall, so the path ends on the closest cell.
        final path = AStar().findPath(
          grid,
          Vector2(1.5, 3.5),
          Vector2(4.5, 3.5),
        );
        expect(path.status, NavigationPathStatus.partial);
        expect(path.waypoints.last, isNot(Vector2(4.5, 3.5)));
      });

      test('does not start where the agent overlaps an obstacle', () {
        final grid = gridFromText([
          '.......',
          '.......',
          '...#...',
          '.......',
        ]);
        const agent = NavigationAgentType(radius: 0.4);
        // In a cell where the agent fits, but only 0.1 from the obstacle.
        final from = Vector2(2.9, 2.5);
        final path = AStar().findPath(
          grid,
          from,
          Vector2(0.5, 2.5),
          agentType: agent,
        );
        expect(path.isComplete, isTrue);
        expect(path.waypoints.first, Vector2(2.5, 2.5));
      });

      test('starts from the closest walkable cell', () {
        // The start is inside of the obstacle.
        final from = Vector2(4.5, 3.5);
        final path = AStar().findPath(grid, from, Vector2(8.5, 3.5));
        expect(path.isComplete, isTrue);
        expect(path.waypoints.first, isNot(from));
        expect(grid.cellAt(path.waypoints.first), isNot(grid.cellAt(from)));
        expectWalkable(grid, path, NavigationAgentType.point);
      });

      test('has no path from outside of the grid', () {
        final path = AStar().findPath(grid, Vector2(-100, 0), Vector2(5, 5));
        expect(path.status, NavigationPathStatus.none);
        expect(path.isEmpty, isTrue);
      });
    });
  });

  group('NavigationSearchRecorder', () {
    test('records the nodes that a search looked at', () {
      final grid = gridFromText([
        '..........',
        '....#.....',
        '....#.....',
        '..........',
      ]);
      final recorder = NavigationSearchRecorder();
      final start = grid.indexOf(0, 1);
      final goal = grid.indexOf(9, 1);
      final result = AStar().search(grid, start, goal, recorder: recorder);
      expect(result.isComplete, isTrue);
      // In the order they were explored, from the start to the goal.
      expect(recorder.closed.first, start);
      expect(recorder.closed.last, goal);
      expect(recorder.closed.toSet(), hasLength(recorder.closed.length));
      expect(recorder.closed, containsAll(result.nodes));
    });

    test('only records the nodes still to explore once each', () {
      // Expensive areas make the search find cheaper ways to nodes that it
      // has already queued, which leaves outdated entries in its queue.
      final random = Random(3);
      final aStar = AStar();
      final recorder = NavigationSearchRecorder();
      for (var round = 0; round < 20; round++) {
        final grid = gridFromText(
          [
            for (var y = 0; y < 16; y++)
              [for (var x = 0; x < 16; x++) _randomCell(random)].join(),
          ],
          areaCosts: {4: 3},
        );
        final walkable = [
          for (var i = 0; i < grid.nodeCount; i++)
            if (grid.isWalkable(i, NavigationAgentType.point)) i,
        ];
        aStar.search(
          grid,
          walkable.first,
          walkable.last,
          maxIterations: 40,
          recorder: recorder,
        );
        expect(recorder.open.toSet(), hasLength(recorder.open.length));
        final closed = recorder.closed.toSet();
        for (final node in recorder.open) {
          expect(closed, isNot(contains(node)));
        }
      }
    });

    test('stops after the maximum number of iterations', () {
      final grid = gridFromText(['.' * 50]);
      final recorder = NavigationSearchRecorder();
      final result = AStar().search(
        grid,
        0,
        49,
        maxIterations: 5,
        recorder: recorder,
      );
      expect(result.isComplete, isFalse);
      expect(recorder.closed.length, lessThanOrEqualTo(7));
    });

    test('forgets the previous search', () {
      final grid = gridFromText(['.' * 10]);
      final recorder = NavigationSearchRecorder();
      final aStar = AStar()..search(grid, 0, 9, recorder: recorder);
      expect(recorder.closed, hasLength(10));

      aStar.search(grid, 4, 5, recorder: recorder);
      expect(recorder.closed, [4, 5]);

      // Also when there is no path to search for.
      aStar.findPath(
        grid,
        Vector2(-100, 0),
        Vector2(5, 0.5),
        recorder: recorder,
      );
      expect(recorder.closed, isEmpty);
      expect(recorder.open, isEmpty);
    });
  });
}
