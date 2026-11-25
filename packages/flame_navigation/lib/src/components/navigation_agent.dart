import 'package:flame/components.dart';
import 'package:flame_navigation/src/components/navigation_region.dart';
import 'package:flame_navigation/src/core/navigation_agent_type.dart';
import 'package:flame_navigation/src/core/navigation_path.dart';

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
class NavigationAgent({
  /// The region to find paths through, or null to find it by itself.
  var NavigationRegion? region,

  /// The kind of agent, which tells where it fits.
  var NavigationAgentType agentType = NavigationAgentType.point,

  /// The speed that the agent moves at, in world units per second.
  var double maxSpeed = 100,

  /// How close to a waypoint the agent has to be to have reached it, in
  /// world units.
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
  void onMount() {
    super.onMount();
    _owner = parent;
    _agents[parent] = this;
  }

  @override
  void onRemove() {
    final owner = _owner;
    if (owner != null && _agents[owner] == this) {
      _agents[owner] = null;
    }
    _owner = null;
    super.onRemove();
  }

  @override
  void update(double dt) {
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
    final cached = _region;
    if (cached != null && cached.isMounted) {
      return cached;
    }
    return NavigationRegion.of(this, position: parent.absolutePosition);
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

  void _follow(double dt) {
    if (_isFinished) {
      desiredVelocity.setZero();
      return;
    }
    final waypoints = _path.waypoints;
    final position = parent.absolutePosition;
    while (_waypoint < waypoints.length - 1 &&
        position.distanceTo(waypoints[_waypoint]) <= arrivalDistance) {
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
}
