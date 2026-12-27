import 'dart:math' as math;
import 'dart:ui';

import 'package:collection/collection.dart';
import 'package:flame/components.dart';
import 'package:flame/extensions.dart';
import 'package:flame_tiled/src/mutable_rect.dart';
import 'package:flame_tiled/src/renderable_layers/renderable_layer.dart';
import 'package:flame_tiled/src/simple_flips.dart';
import 'package:flame_tiled/src/tile_animation.dart';
import 'package:flame_tiled/src/tile_atlas.dart';
import 'package:meta/meta.dart';
import 'package:tiled/tiled.dart';

/// An object layer is part of the component tree so that components can be
/// added to it and be rendered at the depth of the layer.
///
/// When [renderTileObjects] is true it draws its tile objects, which are the
/// objects that have an image, the way that Tiled does. Other objects, like
/// rectangles and points, are never drawn.
@internal
class ObjectLayer({
  required super.layer,
  required super.map,
  required super.destTileSize,
  required final TiledAtlas tiledAtlas,
  required final Map<Tile, TileFrames> animationFrames,
  required final bool ignoreFlip,
  required final Paint Function(double opacity) layerPaintFactory,
  final bool renderTileObjects = false,
  super.filterQuality,
}) extends RenderableLayer<ObjectGroup> with ImageRetainer {
  late Paint _layerPaint = resolveLayerPaint(layerPaintFactory);

  final _tileObjects = <_TileObject>[];
  final _animations = <TileAnimation>[];

  @override
  Iterable<Image> get retainedImages {
    final atlas = tiledAtlas.atlas;
    return !renderTileObjects || atlas == null ? const [] : [atlas];
  }

  @override
  void onOpacityChanged() {
    _layerPaint = resolveLayerPaint(layerPaintFactory);
  }

  @override
  void refreshCache() {
    _tileObjects.clear();
    _animations.clear();
    if (!renderTileObjects || tiledAtlas.atlas == null) {
      return;
    }

    final objects = layer.objects.toList();
    if (layer.drawOrder == DrawOrder.topDown) {
      // A stable sort, so that objects with the same y keep their order.
      mergeSort(objects, compare: (a, b) => a.y.compareTo(b.y));
    }
    for (final object in objects) {
      final tileObject = _createTileObject(object);
      if (tileObject != null) {
        _tileObjects.add(tileObject);
      }
    }
  }

  _TileObject? _createTileObject(TiledObject object) {
    final gid = Gid.fromInt(object.gid ?? 0);
    if (gid.tile == 0) {
      return null;
    }
    final tileset = map.tilesetByTileGId(gid.tile);
    final tile = map.tileByGid(gid.tile);
    final image = tile?.image ?? tileset.image;
    if (tile == null || image?.source == null) {
      return null;
    }
    final imagePath = TiledAtlas.imagePath(tileset, image!);
    if (!tiledAtlas.contains(imagePath)) {
      return null;
    }

    final source = MutableRect.fromRect(
      tileset
          .computeDrawRect(tile)
          .toRect()
          .shift(tiledAtlas.offsets[imagePath]!),
    );
    if (tile.animation.isNotEmpty) {
      final frames = animationFrames[tile] ??= TileFrames.of(
        tile,
        tileset,
        tiledAtlas,
      );
      _animations.add(TileAnimation(source, frames));
    }

    final flips = map.orientation == MapOrientation.hexagonal
        ? SimpleFlips.fromHexagonalFlips(gid.flips)
        : SimpleFlips.fromFlips(gid.flips);
    return _TileObject(
      object,
      source: source,
      position: _positionInMap(object),
      center: _centerOf(object, tileset, flips, source),
      flips: flips,
    );
  }

  /// The position of the [object] in the pixels of the map.
  ///
  /// Objects in isometric maps are placed along the axes of the tiles, where
  /// the height of a tile is the unit for both axes.
  Offset _positionInMap(TiledObject object) {
    if (map.orientation != MapOrientation.isometric) {
      return Offset(object.x, object.y);
    }
    final tileX = object.x / map.tileHeight;
    final tileY = object.y / map.tileHeight;
    return Offset(
      (tileX - tileY + map.height) * map.tileWidth / 2,
      (tileX + tileY) * map.tileHeight / 2,
    );
  }

  /// The center of the image of the [object], relative to its position.
  Offset _centerOf(
    TiledObject object,
    Tileset tileset,
    SimpleFlips flips,
    Rect source,
  ) {
    final width = object.width;
    final height = object.height;
    final alignment = switch (tileset.objectAlignment) {
      ObjectAlignment.unspecified =>
        map.orientation == MapOrientation.isometric
            ? ObjectAlignment.bottom
            : ObjectAlignment.bottomLeft,
      final alignment => alignment,
    };
    var x = switch (alignment) {
      ObjectAlignment.topLeft ||
      ObjectAlignment.left ||
      ObjectAlignment.bottomLeft => width / 2,
      ObjectAlignment.topRight ||
      ObjectAlignment.right ||
      ObjectAlignment.bottomRight => -width / 2,
      _ => 0.0,
    };
    var y = switch (alignment) {
      ObjectAlignment.topLeft ||
      ObjectAlignment.top ||
      ObjectAlignment.topRight => height / 2,
      ObjectAlignment.bottomLeft ||
      ObjectAlignment.bottom ||
      ObjectAlignment.bottomRight => -height / 2,
      _ => 0.0,
    };

    // The offset of the tileset is stretched together with the image.
    final tileOffset = tileset.tileOffset;
    if (tileOffset != null) {
      x += tileOffset.x * width / source.width;
      y += tileOffset.y * height / source.height;
    }
    // A quarter turn swaps the width and the height of the image, but keeps its
    // bottom left corner in place.
    if (!flips.isHexagonal && flips.angle.isOdd) {
      x += (height - width) / 2;
      y += (height - width) / 2;
    }
    return Offset(x, y);
  }

  @override
  void update(double dt) {
    for (final animation in _animations) {
      animation.update(dt);
    }
  }

  @override
  void render(Canvas canvas) {
    if (_tileObjects.isEmpty) {
      return;
    }
    final atlas = tiledAtlas.atlas!;
    final view = cullRect;

    canvas.save();
    canvas.scale(scaleX, scaleY);
    for (final tileObject in _tileObjects) {
      if (!tileObject.object.visible ||
          (view != null && !_isVisibleIn(view, tileObject))) {
        continue;
      }
      canvas.save();
      canvas.translate(tileObject.position.dx, tileObject.position.dy);
      canvas.rotate(tileObject.object.rotation * math.pi / 180);
      canvas.translate(tileObject.center.dx, tileObject.center.dy);
      final flips = tileObject.flips;
      canvas.rotate(
        flips.angle * (flips.isHexagonal ? math.pi / 3 : math.pi / 2),
      );
      if (flips.flip && !ignoreFlip) {
        canvas.scale(-1, 1);
      }
      canvas.drawImageRect(
        atlas,
        tileObject.source,
        tileObject.destination,
        _layerPaint,
      );
      canvas.restore();
    }
    canvas.restore();
  }

  bool _isVisibleIn(Rect view, _TileObject tileObject) {
    final position = tileObject.position;
    final reach = tileObject.reach;
    return (position.dx + reach) * scaleX >= view.left &&
        (position.dx - reach) * scaleX <= view.right &&
        (position.dy + reach) * scaleY >= view.top &&
        (position.dy - reach) * scaleY <= view.bottom;
  }
}

/// What is needed to draw a tile object, in the pixels of the map.
class _TileObject(
  final TiledObject object, {

  /// The area of the image in the atlas, which changes when it is animated.
  required final MutableRect source,

  /// Where the object is, which is also the point that it rotates around.
  required final Offset position,

  /// The center of the image, relative to [position] and before rotating.
  required final Offset center,
  required final SimpleFlips flips,
}) {
  /// Where the image is drawn, relative to its center.
  late final Rect destination = Rect.fromCenter(
    center: Offset.zero,
    width: object.width,
    height: object.height,
  );

  /// How far from [position] the image can reach in any rotation.
  late final double reach = center.distance + destination.bottomRight.distance;
}
