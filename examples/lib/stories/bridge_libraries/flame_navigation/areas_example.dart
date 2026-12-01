import 'package:examples/commons/ember.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/extensions.dart';
import 'package:flame/game.dart';
import 'package:flame_navigation/flame_navigation.dart';
import 'package:material_ui/material_ui.dart';

const _mud = 1;
const _water = 2;

/// The area that the example plays in, which the camera shows.
const _bounds = Rect.fromLTWH(0, 0, 480, 320);

class AreasExample() extends FlameGame {
  this
    : super(
        world: _AreasWorld(),
        camera: CameraComponent.withFixedResolution(
          width: _bounds.width,
          height: _bounds.height,
        )..viewfinder.position = _bounds.center.toVector2(),
      );

  static const String description = '''
    Tap anywhere to send Ember there. Ember is made of fire, so it never walks
    into the water, and it doesn't like the mud.

    - Each cell of the grid belongs to an area. Here the floor is area 0, the
      mud (brown) is area 1 and the water (blue) is area 2.
    - Each area has a cost. Walking through the mud costs 4 times more than
      walking on the floor, so Ember walks around the mud when the way around
      is not too long.
    - An agent only walks on the areas of its `areaMask`. The mask of Ember
      leaves out the water, so Ember always crosses the river on the bridge.
  ''';
}

class _AreasWorld() extends World with TapCallbacks {
  final NavigationAgent _agent = NavigationAgent(
    agentType: NavigationAgentType(
      radius: 8,
      // The floor and the mud, but not the water.
      areaMask: NavigationArea.maskOf([NavigationArea.walkable, _mud]),
    ),
    maxSpeed: 80,
  )..debugMode = true;

  @override
  void onLoad() {
    const waterTop = Rect.fromLTWH(200, 0, 40, 130);
    const waterBottom = Rect.fromLTWH(200, 190, 40, 130);
    const mud = Rect.fromLTWH(320, 100, 60, 120);
    addAll([
      for (final rect in [waterTop, waterBottom])
        RectangleComponent.fromRect(
          rect,
          paint: Paint()..color = const Color(0xFF4FA3E0),
        ),
      RectangleComponent.fromRect(
        mud,
        paint: Paint()..color = const Color(0xFF8B5A2B),
      ),
      NavigationRegion(
        bounds: _bounds,
        cellSize: 8,
        areaCosts: {_mud: 4},
        sources: [
          ShapesNavigationSource([
            NavigationPolygon.rect(waterTop, area: _water),
            NavigationPolygon.rect(waterBottom, area: _water),
            NavigationPolygon.rect(mud, area: _mud),
          ]),
        ],
        debug: NavigationDebug(
          flags: {
            NavigationDebugFlag.path,
            NavigationDebugFlag.target,
          },
        ),
      ),
      _Ember(position: Vector2(60, 60), size: Vector2.all(20), agent: _agent),
    ]);
    _agent.target = Vector2(440, 160);
  }

  @override
  void onTapDown(TapDownEvent event) => _agent.target = event.localPosition;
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
