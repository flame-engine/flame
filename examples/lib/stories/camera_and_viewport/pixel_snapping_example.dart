import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/palette.dart';
import 'package:material_ui/material_ui.dart';

class PixelSnappingExample({
  bool pixelSnapping = false,
  double? pixelRatio,
}) extends FlameGame with TapCallbacks {
  static const description = '''
This example shows how `CameraComponent.pixelSnapping` avoids the rounding
errors that show up as thin lines between the tiles of a tile map.

The camera slowly pans over a floor of sprite tiles with a fixed resolution,
which is scaled up to fit the window, so the edges of the tiles usually end up
between two physical pixels of the screen. The background is magenta, so
wherever it is visible between the tiles there is a seam. The seams come and go while the
camera moves and are easiest to see on a screen with a fractional device pixel
ratio. Resize the window to try other scales.

Tap anywhere to toggle pixel snapping, which makes the camera scale and
position the world in whole physical pixels.
''';

  static const tileSize = 16.0;

  /// The number of tiles along each side of the floor.
  static const tileCount = 12;

  /// The size of the floor in the world.
  static final floorSize = Vector2.all(tileSize * tileCount);

  this
    : super(
        camera: CameraComponent.withFixedResolution(
          width: 144,
          height: 96,
          pixelSnapping: pixelSnapping,
          pixelRatio: pixelRatio,
        ),
      );

  late final TextComponent _status;
  double _time = 0;

  @override
  Color backgroundColor() => const Color(0xFFFF00FF);

  @override
  Future<void> onLoad() async {
    final tileset = await images.load(
      'assets/images/0x72_DungeonTilesetII_v1.4.png',
    );
    // The floor tiles are in a block of three columns in the tileset.
    final floorTiles = [
      for (var i = 0; i < 8; i++)
        Sprite(
          tileset,
          srcPosition: Vector2(tileSize * (1 + i % 3), tileSize * (4 + i ~/ 3)),
          srcSize: Vector2.all(tileSize),
        ),
    ];
    final random = Random(0);
    for (var x = 0; x < tileCount; x++) {
      for (var y = 0; y < tileCount; y++) {
        world.add(
          SpriteComponent(
            sprite: floorTiles[random.nextInt(floorTiles.length)],
            position: Vector2(x * tileSize, y * tileSize),
            size: Vector2.all(tileSize),
          ),
        );
      }
    }
    _status = TextComponent(
      position: Vector2.all(2),
      textRenderer: TextPaint(
        style: TextStyle(
          fontSize: 6,
          color: BasicPalette.white.color,
          backgroundColor: BasicPalette.black.color,
        ),
      ),
    );
    camera.viewport.add(_status);
    _updateStatus();
    _moveCamera();
  }

  @override
  void update(double dt) {
    super.update(dt);
    _time += dt;
    _moveCamera();
  }

  /// Pans the camera in a circle within the floor, slowly enough for the
  /// viewfinder to be in between two physical pixels most of the time.
  void _moveCamera() {
    const radius = 8.0;
    const speed = 0.2;
    camera.viewfinder.position = Vector2(
      floorSize.x / 2 + radius * cos(_time * speed),
      floorSize.y / 2 + radius * sin(_time * speed),
    );
  }

  @override
  void onTapDown(TapDownEvent event) {
    camera.pixelSnapping = !camera.pixelSnapping;
    _updateStatus();
  }

  void _updateStatus() {
    _status.text = 'Pixel snapping: ${camera.pixelSnapping ? 'on' : 'off'}';
  }
}
