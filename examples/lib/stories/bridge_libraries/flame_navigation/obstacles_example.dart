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

class ObstaclesExample() extends FlameGame {
  this
    : super(
        world: _ObstaclesWorld(),
        camera: CameraComponent.withFixedResolution(
          width: _bounds.width,
          height: _bounds.height,
        )..viewfinder.position = _bounds.center.toVector2(),
      );

  static const String description = '''
    Ember walks back and forth between the two sides of the wall. Tap a door
    (red when closed) to open or close it, and drag the boxes around to get in
    the way of Ember.

    - The doors and the boxes are `NavigationObstacle`s. When one is added,
      removed or moved, only the part of the grid around it is baked again.
      That part flashes in blue.
    - Ember finds a new path each time that the grid changes. When both doors
      are closed, it goes as close as it can, and waits there.
  ''';
}

class _ObstaclesWorld() extends World {
  @override
  void onLoad() {
    final left = Vector2(40, 160);
    final right = Vector2(440, 160);
    late final NavigationAgent agent;
    agent = NavigationAgent(
      agentType: const NavigationAgentType(radius: 8),
      maxSpeed: 80,
      // Back and forth, for ever.
      onTargetReached: () =>
          agent.target = agent.target == right ? left : right,
    )..debugMode = true;
    addAll([
      // A wall with two doors.
      _wall(230, 0, 20, 60),
      _wall(230, 100, 20, 120),
      _wall(230, 260, 20, 60),
      _Door(position: Vector2(230, 60), isOpen: true),
      _Door(position: Vector2(230, 220)),
      _Box(position: Vector2(120, 100)),
      _Box(position: Vector2(140, 220)),
      _Box(position: Vector2(340, 160)),
      NavigationRegion(
        bounds: _bounds,
        cellSize: 8,
        sources: [HitboxNavigationSource(this)],
        debug: NavigationDebug(
          flags: {
            NavigationDebugFlag.dirtyRegions,
            NavigationDebugFlag.path,
            NavigationDebugFlag.target,
          },
        ),
      )..debugMode = true,
      _Ember(position: left.clone(), size: Vector2.all(20), agent: agent),
    ]);
    agent.target = right;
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

/// A door in the wall, which is an obstacle while it is closed.
class _Door({required super.position, bool isOpen = false})
    extends PositionComponent
    with TapCallbacks {
  this : super(size: Vector2(20, 40));

  bool _isOpen = isOpen;

  /// The obstacle that is only there while the door is closed. Adding and
  /// removing it bakes the part of the grid under it again.
  late final NavigationObstacle _obstacle = NavigationObstacle.rectangle(
    size: size,
  );

  static final Paint _closedPaint = Paint()..color = Colors.red.shade700;
  static final Paint _openPaint = Paint()
    ..color = Colors.red.shade700
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;

  @override
  void onLoad() {
    if (!_isOpen) {
      add(_obstacle);
    }
  }

  @override
  void onTapDown(TapDownEvent event) {
    _isOpen = !_isOpen;
    if (_isOpen) {
      _obstacle.removeFromParent();
    } else {
      add(_obstacle);
    }
  }

  @override
  void render(Canvas canvas) {
    canvas.drawRect(size.toRect(), _isOpen ? _openPaint : _closedPaint);
  }
}

/// A box that can be dragged around, and is baked wherever it is.
class _Box({required super.position})
    extends NavigationObstacle
    with DragCallbacks {
  this : super.rectangle(size: Vector2.all(24), anchor: Anchor.center);

  static final Paint _paint = Paint()..color = const Color(0xFFB07A3C);

  @override
  void render(Canvas canvas) => canvas.drawRect(size.toRect(), _paint);

  @override
  void onDragUpdate(DragUpdateEvent event) {
    super.onDragUpdate(event);
    position.add(event.localDelta);
  }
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
