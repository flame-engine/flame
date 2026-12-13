import 'dart:typed_data';

import 'package:flame/extensions.dart';
import 'package:flame_navigation/src/core/navigation_agent_type.dart';

/// A graph that agents can find their way through, made of nodes that are
/// identified by integers from 0 to [nodeCount] - 1.
///
/// A `NavigationGrid` is a graph where the nodes are the cells of the grid.
abstract interface class NavigationGraph() {
  /// Creates a graph.
  this;

  /// The number of nodes in the graph.
  int get nodeCount;

  /// The most neighbors that a node can have, which is the size that the
  /// buffers given to [neighbors] need to have.
  int get maxNeighbors;

  /// Whether an agent of the given [agentType] can stand on the [node].
  bool isWalkable(int node, NavigationAgentType agentType);

  /// Writes the neighbors of the [node] that an agent of the given [agentType]
  /// can move to into [outNodes], and the cost of moving to each of them into
  /// [outCosts], then returns how many there are.
  int neighbors(
    int node,
    NavigationAgentType agentType,
    Int32List outNodes,
    Float64List outCosts,
  );

  /// An estimate of the cost of going from the node [from] to the node [to].
  ///
  /// The estimate must be consistent: from any node, it is never greater
  /// than the cost of moving to one of its neighbors plus the estimate from
  /// that neighbor, and it is 0 from [to] itself. Then it is also never
  /// greater than the cost of the cheapest path.
  ///
  /// `AStar` doesn't look at a node again once it has explored it, so with
  /// an estimate that is not consistent, the paths that it finds may not be
  /// the cheapest ones.
  double heuristic(int from, int to);

  /// The node that is the closest to the given world [position] and that an
  /// agent of the given [agentType] can stand on, or null when there is none
  /// near enough.
  int? nodeAt(Vector2 position, NavigationAgentType agentType);

  /// The position of the [node] in the world, written into [output] when it
  /// is given.
  Vector2 positionOf(int node, [Vector2? output]);

  /// Whether an agent of the given [agentType] can walk in a straight line
  /// from [from] to [to], both in world coordinates.
  bool hasLineOfSight(Vector2 from, Vector2 to, NavigationAgentType agentType);

  /// The cost of walking in a straight line from [from] to [to], both in
  /// world coordinates, or null when an agent of the given [agentType] can't
  /// walk there, see [hasLineOfSight].
  ///
  /// The cost is the length of the line, where each part of it is
  /// multiplied by the cost of the area that it goes through.
  double? lineCost(Vector2 from, Vector2 to, NavigationAgentType agentType);
}
