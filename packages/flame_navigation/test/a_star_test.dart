import 'dart:math';
import 'dart:typed_data';

import 'package:collection/collection.dart';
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
  });
}
