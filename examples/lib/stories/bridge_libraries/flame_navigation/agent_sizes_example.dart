import 'package:examples/commons/ember.dart';
import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/extensions.dart';
import 'package:flame/game.dart';
import 'package:flame_navigation/flame_navigation.dart';
import 'package:material_ui/material_ui.dart';

/// The area that the example plays in, which the camera shows.
const _bounds = Rect.fromLTWH(0, 0, 480, 320);

class AgentSizesExample() extends FlameGame {
  this
    : super(
        world: _AgentSizesWorld(),
        camera: CameraComponent.withFixedResolution(
          width: _bounds.width,
          height: _bounds.height,
        )..viewfinder.position = _bounds.center.toVector2(),
      );

  static const String description = '''
    Three Embers of different sizes share one grid. Tap anywhere to send all of
    them there. Each one goes through the smallest gap in the wall that it fits
    through.

    - When the grid is baked, each cell gets its clearance: how far it is from
      the closest wall. The colors show it, from orange close to a wall to
      blue far from it.
    - An agent only walks on the cells where its radius fits, so one grid
      works for agents of any size.
  ''';
}

class _AgentSizesWorld() extends World with TapCallbacks {
  final List<NavigationAgent> _agents = [];

  @override
  void onLoad() {
    addAll([
      // A wall with three gaps: 28 wide at the top, 16 in the middle and 44
      // at the bottom.
      _wall(230, 0, 20, 60),
      _wall(230, 88, 20, 64),
      _wall(230, 168, 20, 62),
      _wall(230, 274, 20, 46),
      NavigationRegion(
        bounds: _bounds,
        cellSize: 4,
        sources: [HitboxNavigationSource(this)],
        debug: NavigationDebug(
          flags: {
            NavigationDebugFlag.clearance,
            NavigationDebugFlag.path,
            NavigationDebugFlag.radius,
          },
        ),
      )..debugMode = true,
    ]);
    // A medium, a small and a big Ember.
    for (final (y, radius) in [(80.0, 9.0), (160.0, 4.0), (240.0, 16.0)]) {
      final agent = NavigationAgent(
        agentType: NavigationAgentType(radius: radius),
        maxSpeed: 80,
      )..debugMode = true;
      _agents.add(agent);
      add(
        _Ember(
          position: Vector2(60, y),
          size: Vector2.all(radius * 2.5),
          agent: agent,
        ),
      );
    }
    _goTo(Vector2(420, 160));
  }

  @override
  void onTapDown(TapDownEvent event) => _goTo(event.localPosition);

  void _goTo(Vector2 position) {
    for (final agent in _agents) {
      agent.target = position;
    }
  }
}

/// A grey wall with a hitbox, which the `HitboxNavigationSource` bakes.
RectangleComponent _wall(double x, double y, double width, double height) {
  return RectangleComponent(
    position: Vector2(x, y),
    size: Vector2(width, height),
    paint: Paint()..color = const Color(0xFF5A6370),
    children: [RectangleHitbox()],
  );
}

/// Ember, which walks with its [agent] and looks the way that it walks.
class _Ember({
  required super.position,
  required super.size,
  required final NavigationAgent agent,
}) extends Ember {
  @override
  Future<void> onLoad() async {
    await super.onLoad();
    add(agent);
  }

  @override
  void update(double dt) {
    super.update(dt);
    // Ember looks to the right, so it is flipped to walk to the left.
    final speed = agent.desiredVelocity.x;
    if ((speed < -1 && !isFlippedHorizontally) ||
        (speed > 1 && isFlippedHorizontally)) {
      flipHorizontally();
    }
  }
}
