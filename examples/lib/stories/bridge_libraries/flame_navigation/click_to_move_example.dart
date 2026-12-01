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

class ClickToMoveExample() extends FlameGame {
  this
    : super(
        world: _ClickToMoveWorld(),
        camera: CameraComponent.withFixedResolution(
          width: _bounds.width,
          height: _bounds.height,
        )..viewfinder.position = _bounds.center.toVector2(),
      );

  static const String description = '''
    Tap anywhere to send Ember there. Ember finds its way around the walls.

    - The walls are rectangles with hitboxes. The `NavigationRegion` bakes them
      into a grid with a `HitboxNavigationSource`.
    - Ember has a `NavigationAgent` as a child. Setting the `target` of the
      agent makes Ember walk there.
    - The green line is the path that Ember follows. It goes straight from one
      corner to the next.
  ''';
}

class _ClickToMoveWorld() extends World with TapCallbacks {
  final NavigationAgent _agent = NavigationAgent(
    agentType: const NavigationAgentType(radius: 8),
    maxSpeed: 80,
  )..debugMode = true;

  @override
  void onLoad() {
    addAll([
      _wall(100, 0, 20, 200),
      _wall(220, 120, 20, 200),
      _wall(340, 0, 20, 140),
      _wall(340, 200, 140, 20),
      NavigationRegion(
        bounds: _bounds,
        cellSize: 8,
        sources: [HitboxNavigationSource(this)],
        debug: NavigationDebug(
          flags: {
            NavigationDebugFlag.path,
            NavigationDebugFlag.target,
          },
        ),
      ),
      _Ember(position: Vector2(40, 160), size: Vector2.all(20), agent: _agent),
    ]);
  }

  @override
  void onTapDown(TapDownEvent event) => _agent.target = event.localPosition;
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
