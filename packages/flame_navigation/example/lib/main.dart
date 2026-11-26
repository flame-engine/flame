import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame_navigation/flame_navigation.dart';
import 'package:material_ui/material_ui.dart' hide Draggable;

void main() {
  runApp(GameWidget(game: NavigationExample()));
}

/// Tap anywhere to send the agents there.
class NavigationExample() extends FlameGame<NavigationWorld> {
  this
    : super(
        world: NavigationWorld(),
        camera: CameraComponent.withFixedResolution(width: 800, height: 500),
      );

  @override
  Color backgroundColor() => const Color(0xFF1B1E23);

  @override
  Future<void> onLoad() async {
    camera.viewfinder.anchor = Anchor.topLeft;
    camera.viewport.add(
      TextComponent(
        text: 'Tap to move the agents',
        position: Vector2(8, 8),
        textRenderer: TextPaint(
          style: const TextStyle(fontSize: 14, color: Color(0xAAFFFFFF)),
        ),
      ),
    );
  }
}

class NavigationWorld() extends World with TapCallbacks {
  late final NavigationRegion region;
  final List<NavigationAgent> agents = [];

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

    for (final (radius, color, position) in [
      (6.0, const Color(0xFF4FC3F7), Vector2(60, 60)),
      (12.0, const Color(0xFF81C784), Vector2(60, 250)),
      (20.0, const Color(0xFFF06292), Vector2(60, 430)),
    ]) {
      final agent = NavigationAgent(
        agentType: NavigationAgentType(radius: radius),
        maxSpeed: 160,
      );
      agents.add(agent);
      add(
        CircleComponent(
          radius: radius,
          position: position,
          anchor: Anchor.center,
          paint: Paint()..color = color,
          children: [agent],
        ),
      );
    }
  }

  static const int _mud = 1;

  @override
  void onTapDown(TapDownEvent event) {
    for (final agent in agents) {
      agent.target = event.localPosition;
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
