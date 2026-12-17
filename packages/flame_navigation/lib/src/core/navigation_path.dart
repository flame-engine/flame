import 'package:flame/extensions.dart';

/// How well a [NavigationPath] gets to where it was asked to go.
enum NavigationPathStatus() {
  /// The path goes all the way to the target.
  complete,

  /// The target cannot be reached, so the path goes as close to it as it can.
  ///
  /// This is also the case when the target is inside of an obstacle, or too
  /// close to one for the agent to stand there.
  partial,

  /// There is no path, for example because the start is not on the
  /// navigation grid.
  none,
}

/// A path found through a navigation graph, as a list of [waypoints] in world
/// coordinates to walk through one after the other.
class const NavigationPath(
  /// The points to walk through, the first one being where the path starts.
  final List<Vector2> waypoints,

  /// Whether the path goes all the way to the target.
  final NavigationPathStatus status,
) {
  /// Creates a path through the given [waypoints].
  this;

  /// A path that goes nowhere.
  static const NavigationPath empty = NavigationPath(
    [],
    NavigationPathStatus.none,
  );

  /// Whether the path goes all the way to the target.
  bool get isComplete => status == NavigationPathStatus.complete;

  /// Whether there are no waypoints.
  bool get isEmpty => waypoints.isEmpty;

  /// The length of the path, in world units.
  double get length {
    var length = 0.0;
    for (var i = 1; i < waypoints.length; i++) {
      length += waypoints[i - 1].distanceTo(waypoints[i]);
    }
    return length;
  }

  @override
  String toString() => 'NavigationPath($status, $waypoints)';
}
