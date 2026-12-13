import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:flame/extensions.dart';
import 'package:flame_navigation/src/core/navigation_agent_type.dart';
import 'package:flame_navigation/src/core/navigation_graph.dart';
import 'package:flame_navigation/src/core/navigation_path.dart';

/// Keeps track of the nodes that an [AStar] search looked at, for debugging.
class NavigationSearchRecorder() {
  /// Creates a recorder to give to [AStar.search].
  this;

  /// The nodes that were fully explored, in the order they were explored.
  final List<int> closed = [];

  /// The nodes that were still waiting to be explored when the search ended.
  final List<int> open = [];

  /// Forgets the nodes of the previous search.
  void clear() {
    closed.clear();
    open.clear();
  }
}

/// Finds the cheapest paths through a [NavigationGraph] with the A* algorithm.
///
/// The memory that a search needs is kept between searches, so reusing the
/// same [AStar] for many searches on the same graph does not allocate much.
/// An [AStar] is not meant to run more than one search at a time.
class AStar() {
  Float64List _cost = Float64List(0);
  Int32List _parent = Int32List(0);
  Uint32List _seen = Uint32List(0);
  Uint32List _closed = Uint32List(0);
  int _generation = 0;
  Int32List _neighbors = Int32List(0);
  Float64List _neighborCosts = Float64List(0);
  final HeapPriorityQueue<_OpenNode> _open = HeapPriorityQueue(
    _OpenNode.compare,
  );

  /// Creates an [AStar], which can be used for many searches.
  this;

  void _prepare(NavigationGraph graph) {
    final count = graph.nodeCount;
    if (_cost.length != count) {
      _cost = Float64List(count);
      _parent = Int32List(count);
      _seen = Uint32List(count);
      _closed = Uint32List(count);
      _generation = 0;
    }
    if (_neighbors.length < graph.maxNeighbors) {
      _neighbors = Int32List(graph.maxNeighbors);
      _neighborCosts = Float64List(graph.maxNeighbors);
    }
    _generation++;
    if (_generation == 0xFFFFFFFF) {
      _seen.fillRange(0, count, 0);
      _closed.fillRange(0, count, 0);
      _generation = 1;
    }
    _open.clear();
  }

  /// Searches for the cheapest way from the node [start] to the node [goal]
  /// for an agent of the given [agentType], and returns the nodes along it.
  ///
  /// When the [goal] cannot be reached, or when more than [maxIterations]
  /// nodes would need to be explored, the returned nodes lead to the explored
  /// node that seems the closest to the [goal] instead, and `isComplete` is
  /// false.
  ///
  /// When a [recorder] is given, it is filled with the nodes that the search
  /// looked at.
  ({List<int> nodes, bool isComplete}) search(
    NavigationGraph graph,
    int start,
    int goal, {
    NavigationAgentType agentType = NavigationAgentType.point,
    int maxIterations = 1 << 20,
    NavigationSearchRecorder? recorder,
  }) {
    assert(
      start >= 0 && start < graph.nodeCount,
      'The start node $start is not in the graph',
    );
    assert(
      goal >= 0 && goal < graph.nodeCount,
      'The goal node $goal is not in the graph',
    );
    _prepare(graph);
    recorder?.clear();
    final generation = _generation;
    _cost[start] = 0;
    _parent[start] = -1;
    _seen[start] = generation;
    final startHeuristic = graph.heuristic(start, goal);
    _open.add(_OpenNode(start, startHeuristic, 0));

    var best = start;
    var bestHeuristic = startHeuristic;
    var iterations = 0;
    var isComplete = false;
    while (_open.isNotEmpty) {
      final current = _open.removeFirst();
      final node = current.node;
      if (_closed[node] == generation || current.cost > _cost[node]) {
        // An outdated entry, the node was reached more cheaply since.
        continue;
      }
      _closed[node] = generation;
      recorder?.closed.add(node);
      if (node == goal) {
        best = node;
        isComplete = true;
        break;
      }
      final heuristic = current.estimate - current.cost;
      if (heuristic < bestHeuristic) {
        best = node;
        bestHeuristic = heuristic;
      }
      if (++iterations > maxIterations) {
        break;
      }
      final count = graph.neighbors(
        node,
        agentType,
        _neighbors,
        _neighborCosts,
      );
      for (var i = 0; i < count; i++) {
        final neighbor = _neighbors[i];
        if (_closed[neighbor] == generation) {
          continue;
        }
        final cost = current.cost + _neighborCosts[i];
        if (_seen[neighbor] == generation && cost >= _cost[neighbor]) {
          continue;
        }
        _seen[neighbor] = generation;
        _cost[neighbor] = cost;
        _parent[neighbor] = node;
        _open.add(
          _OpenNode(neighbor, cost + graph.heuristic(neighbor, goal), cost),
        );
      }
    }
    if (recorder != null) {
      // The queue can still hold outdated entries, for nodes that were
      // explored since or that are in it more than once.
      final open = <int>{
        for (final entry in _open.unorderedElements)
          if (_closed[entry.node] != generation) entry.node,
      };
      recorder.open.addAll(open);
    }
    final nodes = <int>[];
    for (var node = best; node != -1; node = _parent[node]) {
      nodes.add(node);
    }
    return (nodes: nodes.reversed.toList(), isComplete: isComplete);
  }

  /// Finds a path for an agent of the given [agentType] from the world
  /// position [from] to the world position [to].
  ///
  /// The path starts at [from] and ends at [to] when they can be walked on,
  /// otherwise at the closest positions that can be, see
  /// [NavigationGraph.nodeAt]. When [to] cannot be reached, or the path ends
  /// somewhere else because [to] cannot be walked on, the path goes as close
  /// to it as it can and its status is [NavigationPathStatus.partial].
  ///
  /// When [smooth] is true, the waypoints that can be skipped by walking in
  /// a straight line are left out, when the line doesn't cost more than the
  /// part of the path that it skips, see [NavigationGraph.lineCost].
  ///
  /// When a [recorder] is given, it is filled with the nodes that the search
  /// looked at, see [search].
  NavigationPath findPath(
    NavigationGraph graph,
    Vector2 from,
    Vector2 to, {
    NavigationAgentType agentType = NavigationAgentType.point,
    bool smooth = true,
    int maxIterations = 1 << 20,
    NavigationSearchRecorder? recorder,
  }) {
    final start = graph.nodeAt(from, agentType);
    final goal = graph.nodeAt(to, agentType);
    if (start == null || goal == null) {
      recorder?.clear();
      return NavigationPath.empty;
    }
    final (:nodes, :isComplete) = search(
      graph,
      start,
      goal,
      agentType: agentType,
      maxIterations: maxIterations,
      recorder: recorder,
    );

    final startPosition = graph.positionOf(start);
    final endPosition = graph.positionOf(nodes.last);
    // The path only gets all the way to [to] when the agent can stand there,
    // and not when it ends on the closest cell instead, for example because
    // [to] is inside of an obstacle.
    final reachesTarget =
        isComplete && graph.hasLineOfSight(endPosition, to, agentType);
    final points = <Vector2>[
      if (graph.hasLineOfSight(from, startPosition, agentType))
        from.clone()
      else
        startPosition,
      for (var i = 1; i < nodes.length - 1; i++) graph.positionOf(nodes[i]),
      if (reachesTarget) to.clone() else endPosition,
    ];
    final waypoints = smooth ? _smooth(graph, points, agentType) : points;
    return NavigationPath(
      waypoints,
      reachesTarget
          ? NavigationPathStatus.complete
          : NavigationPathStatus.partial,
    );
  }

  /// Leaves out the [points] that can be skipped by walking in a straight
  /// line from the previous point that is kept to a later one.
  ///
  /// A line is only used when it costs no more than the points that it
  /// skips, so a path that goes around an expensive area doesn't go straight
  /// through it again.
  static List<Vector2> _smooth(
    NavigationGraph graph,
    List<Vector2> points,
    NavigationAgentType agentType,
  ) {
    if (points.length <= 2) {
      return points;
    }
    // The cost of the path from the first point to each point.
    final costs = Float64List(points.length);
    for (var i = 1; i < points.length; i++) {
      final step =
          graph.lineCost(points[i - 1], points[i], agentType) ??
          points[i - 1].distanceTo(points[i]);
      costs[i] = costs[i - 1] + step;
    }
    bool canSkipTo(int anchor, int next) {
      final cost = graph.lineCost(points[anchor], points[next], agentType);
      final skipped = costs[next] - costs[anchor];
      return cost != null && cost <= skipped + 1e-9 * (1 + skipped);
    }

    final result = [points.first];
    var anchor = 0;
    while (anchor < points.length - 1) {
      var next = anchor + 1;
      while (next + 1 < points.length && canSkipTo(anchor, next + 1)) {
        next++;
      }
      result.add(points[next]);
      anchor = next;
    }
    return result;
  }
}

class const _OpenNode(
  final int node,
  final double estimate,
  final double cost,
) {
  static int compare(_OpenNode a, _OpenNode b) {
    final byEstimate = a.estimate.compareTo(b.estimate);
    // Among nodes with the same estimate, the one that went further is
    // closer to the goal, so it is explored first.
    return byEstimate != 0 ? byEstimate : b.cost.compareTo(a.cost);
  }
}
