import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/extensions.dart';
import 'package:flame/game.dart';
import 'package:flame_navigation/flame_navigation.dart';
import 'package:material_ui/material_ui.dart';

/// The area that the example plays in, which the camera shows.
const _bounds = Rect.fromLTWH(0, 0, 480, 320);

class PathFindingExample() extends FlameGame {
  this
    : super(
        world: _PathFindingWorld(),
        camera: CameraComponent.withFixedResolution(
          width: _bounds.width,
          height: _bounds.height,
        )..viewfinder.position = _bounds.center.toVector2(),
      );

  static const String description = '''
    Paths can also be found without an agent. Drag the green and the red
    circles around, or tap to move the red one.

    - `NavigationRegion.findPath` finds a path between two points. It returns
      a `NavigationPath` with the waypoints and a status, which is shown at the
      bottom.
    - The path is "complete" when it goes all the way, and "partial" when the
      end can't be reached, like inside of the closed room. Then the path goes
      as close to the end as it can.
    - The light cells are the ones that the search looked at.
  ''';
}

class _PathFindingWorld() extends World with TapCallbacks {
  late final NavigationRegion _region;
  late final _Handle _start;
  late final _Handle _end;
  late final _PathView _pathView;
  late final TextComponent _status;

  @override
  void onLoad() {
    addAll([
      _wall(100, 40, 20, 240),
      _wall(200, 0, 20, 140),
      _wall(200, 200, 20, 120),
      // A closed room.
      _wall(320, 60, 120, 16),
      _wall(320, 76, 16, 104),
      _wall(424, 76, 16, 104),
      _wall(320, 180, 120, 16),
      _region = NavigationRegion(
        bounds: _bounds,
        cellSize: 8,
        sources: [HitboxNavigationSource(this)],
        debug: NavigationDebug(
          flags: {NavigationDebugFlag.searchExplored},
        ),
      )..debugMode = true,
      _pathView = _PathView(),
      _start = _Handle(position: Vector2(40, 160), color: Colors.green),
      _end = _Handle(position: Vector2(300, 260), color: Colors.red),
      _status = TextComponent(
        position: Vector2(8, _bounds.bottom - 8),
        anchor: Anchor.bottomLeft,
        priority: 10,
        textRenderer: TextPaint(
          style: const TextStyle(color: Colors.white, fontSize: 12),
        ),
      ),
    ]);
  }

  @override
  void onTapUp(TapUpEvent event) {
    // Not on tap down, which also starts dragging a circle.
    _end.position.setFrom(event.localPosition);
  }

  @override
  void update(double dt) {
    if (!_region.isMounted) {
      return;
    }
    // The circles may have moved, so the path is found again on every frame.
    final path = _region.findPath(_start.position, _end.position);
    _pathView.path = path;
    _status.text = '${path.status.name}: ${path.waypoints.length} waypoints';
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

/// A circle that can be dragged around.
class _Handle({required super.position, required Color color})
    extends CircleComponent
    with DragCallbacks {
  this
    : super(
        radius: 8,
        anchor: Anchor.center,
        priority: 2,
        paint: Paint()..color = color,
      );

  @override
  void onDragUpdate(DragUpdateEvent event) {
    super.onDragUpdate(event);
    position.add(event.localDelta);
  }
}

/// Draws a path, with its waypoints.
class _PathView() extends Component {
  this : super(priority: 1);

  NavigationPath path = NavigationPath.empty;

  static final Paint _linePaint = Paint()
    ..color = Colors.yellow
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
  static final Paint _pointPaint = Paint()..color = Colors.yellow;

  @override
  void render(Canvas canvas) {
    final points = [for (final point in path.waypoints) point.toOffset()];
    canvas.drawPath(Path()..addPolygon(points, false), _linePaint);
    for (final point in points) {
      canvas.drawCircle(point, 3, _pointPaint);
    }
  }
}
