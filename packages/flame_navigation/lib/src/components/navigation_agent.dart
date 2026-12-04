import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame_navigation/src/components/navigation_region.dart';
import 'package:flame_navigation/src/core/navigation_agent_type.dart';
import 'package:flame_navigation/src/core/navigation_path.dart';
import 'package:flame_navigation/src/debug/navigation_debug.dart';
import 'package:flutter/foundation.dart';

/// Makes its parent find its way to a [target] through a
/// [NavigationRegion], avoiding the obstacles.
///
/// Set the [target] and the agent finds a path to it, then moves its parent
/// along it at [maxSpeed] when [autoMove] is true. When [autoMove] is false,
/// the agent only works out the [desiredVelocity] to follow the path with, for
/// games that move their characters in their own way, for example with
/// physics or steering behaviors.
///
/// The path is found again when the region changes, for example when it is
/// baked again, and when the [target] changes, but no more often than every
/// [repathInterval] seconds, so that following a moving target is cheap.
///
/// The agent uses the given [region], otherwise the one that
/// [NavigationRegion.of] finds.
///
/// The agent works in world coordinates, and moves its parent to where that
/// is in the coordinates of the parent's ancestors, so the parent can be
/// anywhere in the world.
///
/// When [debugMode] is true, the path and the target of the agent are drawn as
/// set by the [NavigationRegion.debug] of its region.
class NavigationAgent({
  /// The region to find paths through, or null to find it by itself.
  var NavigationRegion? region,

  /// The kind of agent, which tells where it fits.
  var NavigationAgentType agentType = NavigationAgentType.point,

  /// The speed that the agent moves at, in world units per second.
  var double maxSpeed = 100,

  /// How close to a waypoint the agent has to be to have reached it, in
  /// world units.
  ///
  /// The agent only goes on to the next waypoint early when it can walk
  /// straight there, so that it never cuts the corner of an obstacle.
  var double arrivalDistance = 2,

  /// The least time between two path searches, in seconds.
  var double repathInterval = 0.25,

  /// Whether the agent moves its parent by itself.
  var bool autoMove = true,

  /// Whether the paths take shortcuts instead of going from a cell of the
  /// grid to the next, see [NavigationRegion.findPath].
  var bool smoothPath = true,

  /// Called when the agent reaches its [target].
  var void Function()? onTargetReached,

  /// Called when the agent finds a new path.
  var void Function(NavigationPath path)? onPathChanged,
  super.key,
}) extends Component with ParentIsA<PositionComponent> {
  /// Creates an agent that moves its parent to the [target].
  this;

  static final Expando<NavigationAgent> _agents = Expando('NavigationAgent');

  /// The agent that moves the [component], when the [component] has a
  /// mounted [NavigationAgent] as a child.
  static NavigationAgent? of(Component component) => _agents[component];

  Vector2? _target;
  NavigationPath _path = NavigationPath.empty;
  int _waypoint = 0;
  bool _needsPath = false;
  double _sinceLastPath = double.infinity;
  NavigationRegion? _pathRegion;
  int _pathRevision = -1;
  bool _isFinished = true;
  NavigationRegion? _region;
  PositionComponent? _owner;

  /// The velocity that the agent wants to move with to follow its path, in
  /// world units per second, which is zero when it has nowhere to go.
  final Vector2 desiredVelocity = Vector2.zero();

  /// Where the agent is going, in world coordinates, or null when it is not
  /// going anywhere.
  Vector2? get target => _target;

  /// Sends the agent to [value], in world coordinates, or stops it when null.
  ///
  /// The position is copied, so set the target again when it moves. Setting
  /// the same target again sends the agent back to it when it has stopped
  /// somewhere else.
  set target(Vector2? value) {
    if (value == null) {
      _target = null;
      _path = NavigationPath.empty;
      _needsPath = false;
      _isFinished = true;
      desiredVelocity.setZero();
      return;
    }
    final isSameTarget = _target == value;
    if (isSameTarget && (!_isFinished || _isNear(value))) {
      // Already going there, or already there.
      return;
    }
    if (!isSameTarget && _isFinished) {
      // A new destination after a stop is searched for at once, the
      // throttling is only for following a target that keeps moving.
      _sinceLastPath = double.infinity;
    }
    _target = value.clone();
    _needsPath = true;
    _isFinished = false;
  }

  /// The path that the agent follows.
  NavigationPath get path => _path;

  /// The waypoint of the [path] that the agent is going to, or null when it
  /// is not going anywhere.
  Vector2? get nextWaypoint =>
      _isFinished || _waypoint >= _path.waypoints.length
      ? null
      : _path.waypoints[_waypoint];

  /// Whether the agent got to the end of its path, or has no path.
  ///
  /// When the target cannot be reached, the agent stops as close to it as it
  /// can, so check [isTargetReachable] to tell the two apart.
  bool get isFinished => _isFinished;

  /// Whether the path goes all the way to the [target].
  bool get isTargetReachable => _path.isComplete;

  /// The region that the agent finds its paths through.
  NavigationRegion? get currentRegion => _region;

  /// Finds a path to the [target] again at the next update.
  void repath() {
    _needsPath = true;
    _sinceLastPath = double.infinity;
  }

  bool _isNear(Vector2 point) =>
      isMounted && parent.absolutePosition.distanceTo(point) <= arrivalDistance;

  @override
  @mustCallSuper
  void onMount() {
    super.onMount();
    _owner = parent;
    _agents[parent] = this;
  }

  @override
  @mustCallSuper
  void onRemove() {
    final owner = _owner;
    if (owner != null && _agents[owner] == this) {
      _agents[owner] = null;
    }
    _owner = null;
    super.onRemove();
  }

  @override
  @mustCallSuper
  void update(double dt) {
    super.update(dt);
    final region = _region = _findRegion();
    final target = _target;
    if (region == null || target == null) {
      desiredVelocity.setZero();
      return;
    }
    _sinceLastPath += dt;
    if (_pathRegion != region || _pathRevision != region.revision) {
      if (_isFinished && _path.isComplete && _isNear(target)) {
        // It is already at its target, so it has nowhere to go, and it does
        // not reach the target again.
        _pathRegion = region;
        _pathRevision = region.revision;
      } else {
        _needsPath = true;
      }
    }
    if (_needsPath && (_sinceLastPath >= repathInterval || _path.isEmpty)) {
      _findPath(region, target);
    }
    _follow(dt);
  }

  NavigationRegion? _findRegion() {
    final region = this.region;
    if (region != null) {
      return region;
    }
    // The region is kept while the agent is in it, and found again when it
    // leaves it, for example to walk into another room.
    final position = parent.absolutePosition;
    final cached = _region;
    if (cached != null &&
        cached.isMounted &&
        cached.bounds.contains(position.toOffset())) {
      return cached;
    }
    return NavigationRegion.of(this, position: position);
  }

  void _findPath(NavigationRegion region, Vector2 target) {
    _path = region.findPath(
      parent.absolutePosition,
      target,
      agentType: agentType,
      smooth: smoothPath,
    );
    _pathRegion = region;
    _pathRevision = region.revision;
    _needsPath = false;
    _sinceLastPath = 0;
    _waypoint = _path.waypoints.length > 1 ? 1 : 0;
    _isFinished = _path.isEmpty;
    onPathChanged?.call(_path);
  }

  /// Whether the agent at [position] is done with the [waypoint], and can
  /// go straight to the [next] one.
  ///
  /// Being within [arrivalDistance] of the waypoint is not enough: going
  /// straight from there to the next one could cut the corner of an
  /// obstacle, so the agent also has to see the next waypoint, unless it is
  /// right on the waypoint.
  bool _canSkip(Vector2 position, Vector2 waypoint, Vector2 next) {
    final distance = position.distanceTo(waypoint);
    if (distance > arrivalDistance) {
      return false;
    }
    final region = _region;
    return distance < 1e-6 ||
        region == null ||
        region.grid.hasLineOfSight(position, next, agentType);
  }

  void _follow(double dt) {
    if (_isFinished) {
      desiredVelocity.setZero();
      return;
    }
    final waypoints = _path.waypoints;
    final position = parent.absolutePosition;
    while (_waypoint < waypoints.length - 1 &&
        _canSkip(position, waypoints[_waypoint], waypoints[_waypoint + 1])) {
      _waypoint++;
    }
    final toWaypoint = waypoints[_waypoint] - position;
    final distance = toWaypoint.length;
    if (_waypoint == waypoints.length - 1 && distance <= arrivalDistance) {
      desiredVelocity.setZero();
      if (_needsPath) {
        // This path is out of date, so its end is not where the agent is
        // going anymore: wait for the new one.
        return;
      }
      _isFinished = true;
      if (_path.isComplete) {
        onTargetReached?.call();
      }
      return;
    }
    desiredVelocity
      ..setFrom(toWaypoint)
      ..scaleTo(maxSpeed);
    if (autoMove && distance > 0) {
      final step = (maxSpeed * dt).clamp(0.0, distance);
      final destination = position..addScaled(toWaypoint, step / distance);
      // The parent's position is in the coordinates of its closest ancestor
      // that has a position, like for Flame's own absolute positions.
      final ancestor = parent
          .ancestors()
          .whereType<PositionComponent>()
          .firstOrNull;
      parent.position.setFrom(
        ancestor?.absoluteToLocal(destination) ?? destination,
      );
    }
  }

  static final NavigationDebug _defaultDebug = NavigationDebug();

  @override
  void renderDebugMode(Canvas canvas) {
    final debug = _region?.debug ?? _defaultDebug;
    final paint = Paint()
      ..color = debug.agentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = debug.strokeWidth;
    // The agent works in world coordinates, while the canvas is in the
    // coordinates of the parent, which can be moved, rotated or scaled.
    Offset local(Vector2 world) => parent.absoluteToLocal(world).toOffset();

    final center = parent.absolutePosition;
    final position = local(center);
    if (debug.has(NavigationDebugFlag.radius) && agentType.radius > 0) {
      const sides = 32;
      final outline = [
        for (var i = 0; i < sides; i++)
          local(
            Vector2(cos(i * 2 * pi / sides), sin(i * 2 * pi / sides))
              ..scale(agentType.radius)
              ..add(center),
          ),
      ];
      canvas.drawPath(Path()..addPolygon(outline, true), paint);
    }
    final waypoints = _path.waypoints;
    if (debug.has(NavigationDebugFlag.path) &&
        !_isFinished &&
        waypoints.isNotEmpty) {
      final points = [
        position,
        for (var i = _waypoint; i < waypoints.length; i++) local(waypoints[i]),
      ];
      canvas.drawPoints(PointMode.polygon, points, paint);
      final dot = Paint()..color = debug.agentColor;
      for (final point in points.skip(1)) {
        canvas.drawCircle(point, debug.strokeWidth * 2, dot);
      }
    }
    final target = _target;
    if (debug.has(NavigationDebugFlag.target) && target != null) {
      final cross = local(target);
      final size = debug.strokeWidth * 4;
      canvas
        ..drawLine(
          cross.translate(-size, -size),
          cross.translate(size, size),
          paint,
        )
        ..drawLine(
          cross.translate(-size, size),
          cross.translate(size, -size),
          paint,
        );
    }
    if (debug.has(NavigationDebugFlag.desiredVelocity) &&
        !desiredVelocity.isZero()) {
      canvas.drawLine(
        position,
        local(center + desiredVelocity * 0.25),
        paint,
      );
    }
  }
}
