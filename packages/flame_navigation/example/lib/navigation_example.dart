import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame_navigation/flame_navigation.dart';
import 'package:material_ui/material_ui.dart' hide Draggable;

/// Tap anywhere to send the selected agents there, and use the panel to
/// choose the agents and to look at the navigation debug views.
class NavigationExample() extends FlameGame<NavigationWorld> {
  this
    : super(
        world: NavigationWorld(),
        camera: CameraComponent.withFixedResolution(width: 800, height: 500),
      );

  /// The name of the overlay that shows the control panel.
  static const String panelOverlay = 'panel';

  @override
  Color backgroundColor() => const Color(0xFF1B1E23);

  @override
  Future<void> onLoad() async {
    camera.viewfinder.anchor = Anchor.topLeft;
    camera.viewport.add(
      TextComponent(
        text: 'Tap to move the selected agents',
        position: Vector2(8, 8),
        textRenderer: TextPaint(
          style: const TextStyle(fontSize: 14, color: Color(0xAAFFFFFF)),
        ),
      ),
    );
  }
}

/// One of the agents of the example, with the circle that it moves.
class ExampleAgent(
  /// The agent that moves the [body].
  final NavigationAgent agent,

  /// The circle that the agent moves.
  final CircleComponent body,

  /// The color of the [body].
  final Color color,
) {
  /// Creates an agent of the example.
  this;

  bool _isSelected = true;

  /// Whether the agent goes where the world is tapped. The agents that are
  /// not selected are drawn faded.
  bool get isSelected => _isSelected;
  set isSelected(bool value) {
    _isSelected = value;
    body.paint.color = color.withValues(alpha: value ? 1 : 0.35);
  }
}

class NavigationWorld()
    extends World
    with TapCallbacks, HasGameRef<NavigationExample> {
  late final NavigationRegion region;
  final List<ExampleAgent> agents = [];

  @override
  Future<void> onLoad() async {
    region = NavigationRegion(
      bounds: const Rect.fromLTWH(0, 0, 800, 500),
      cellSize: 8,
      sources: [HitboxNavigationSource(this)],
      areaCosts: {_mud: 4},
    );
    add(region);

    // Walls, with gaps of different widths between them: the narrow gap in
    // the first wall is a shortcut that only the small agents fit through,
    // the big one has to go around the bottom of it.
    for (final rect in const [
      Rect.fromLTWH(200, 0, 24, 200),
      Rect.fromLTWH(200, 228, 24, 212),
      Rect.fromLTWH(420, 60, 24, 440),
      // The gap between these two is closed by a sliding door.
      Rect.fromLTWH(600, 0, 24, 330),
      Rect.fromLTWH(600, 400, 24, 100),
      Rect.fromLTWH(300, 120, 80, 24),
    ]) {
      add(_Wall(rect));
    }
    add(_Pillar(Vector2(320, 360), 40));
    add(_Pillar(Vector2(520, 160), 30));

    // Mud is cheaper to go around when there is a way around.
    region.sources.add(
      ShapesNavigationSource([
        NavigationPolygon.rect(
          const Rect.fromLTWH(460, 300, 120, 200),
          area: _mud,
        ),
      ]),
    );
    add(
      RectangleComponent(
        position: Vector2(460, 300),
        size: Vector2(120, 200),
        paint: Paint()..color = const Color(0x557A5230),
        priority: -1,
      ),
    );

    // A door that slides open and closed.
    add(
      NavigationObstacle.rectangle(
        position: Vector2(600, 330),
        size: Vector2(24, 70),
        children: [
          RectangleComponent(
            size: Vector2(24, 70),
            paint: Paint()..color = const Color(0xFFE5A50A),
          ),
        ],
      )..add(
        MoveEffect.by(
          Vector2(0, -60),
          InfiniteEffectController(
            SequenceEffectController([
              LinearEffectController(1),
              PauseEffectController(2, progress: 1),
              ReverseLinearEffectController(1),
              PauseEffectController(2, progress: 0),
            ]),
          ),
        ),
      ),
    );

    for (final (radius, color, position) in [
      (6.0, const Color(0xFF4FC3F7), Vector2(60, 60)),
      (12.0, const Color(0xFF81C784), Vector2(60, 250)),
      (20.0, const Color(0xFFF06292), Vector2(60, 430)),
    ]) {
      final agent = NavigationAgent(
        agentType: NavigationAgentType(radius: radius),
        maxSpeed: 160,
      );
      final body = CircleComponent(
        radius: radius,
        position: position,
        anchor: Anchor.center,
        paint: Paint()..color = color,
        children: [agent],
      );
      agents.add(ExampleAgent(agent, body, color));
      add(body);
    }
    gameRef.overlays.add(NavigationExample.panelOverlay);
  }

  static const int _mud = 1;

  @override
  void onTapDown(TapDownEvent event) {
    for (final agent in agents) {
      if (agent.isSelected) {
        agent.agent.target = event.localPosition;
      }
    }
  }
}

class _Wall(Rect rect) extends RectangleComponent {
  this
    : super(
        position: Vector2(rect.left, rect.top),
        size: Vector2(rect.width, rect.height),
        paint: Paint()..color = const Color(0xFF5C6370),
        children: [RectangleHitbox()],
      );
}

class _Pillar(Vector2 center, double radius) extends CircleComponent {
  this
    : super(
        position: center,
        radius: radius,
        anchor: Anchor.center,
        paint: Paint()..color = const Color(0xFF5C6370),
        children: [CircleHitbox()],
      );
}
