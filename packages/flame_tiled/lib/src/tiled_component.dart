import 'dart:ui';

import 'package:flame/cache.dart';
import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame_tiled/src/hexagonal_grid.dart';
import 'package:flame_tiled/src/renderable_layers/tile_layers/tile_layer.dart';
import 'package:flame_tiled/src/renderable_tile_map.dart';
import 'package:flame_tiled/src/tile_atlas.dart';
import 'package:flutter/services.dart';
import 'package:tiled/tiled.dart';

/// {@template _tiled_component}
/// A Flame [Component] to render a Tiled TiledMap.
///
/// It uses a preloaded [RenderableTiledMap] to batch rendering calls into
/// Sprite Batches. The map, and the layers of the map, are children of this
/// component.
/// {@endtemplate}
class TiledComponent<T extends FlameGame>(
  /// The map that this component renders, which is a child of this component.
  ///
  /// A map holds the state of its layers, so it can only belong to one
  /// [TiledComponent] at a time.
  final RenderableTiledMap tileMap, {
  super.position,
  super.scale,
  super.angle,
  super.anchor,
  Iterable<Component>? children,
  super.priority,
  super.key,
}) extends PositionComponent with HasGameRef<T> {
  /// This property **cannot** be reassigned at runtime. To make the
  /// [PositionComponent] larger or smaller, change its [scale].
  @override
  set size(Vector2 size) {
    // Intentionally left empty.
  }

  /// This property **cannot** be reassigned at runtime. To make the
  /// [PositionComponent] larger or smaller, change its [scale].
  @override
  set width(double w) {
    // Intentionally left empty.
  }

  /// This property **cannot** be reassigned at runtime. To make the
  /// [PositionComponent] larger or smaller, change its [scale].
  @override
  set height(double h) {
    // Intentionally left empty.
  }

  /// {@macro _tiled_component}
  this
    : assert(
        tileMap.parent == null,
        'A RenderableTiledMap can only belong to one TiledComponent',
      ),
      super(size: tileMap.size) {
    add(tileMap);
    if (children != null) {
      addAll(children);
    }
  }

  /// Loads a [TiledComponent] from a file.
  ///
  /// {@macro renderable_tile_map_path}
  ///
  /// {@macro tiled_images_directory}
  ///
  /// By default, [RenderableTiledMap] renders flipped tiles if they exist.
  /// You can disable it by passing [ignoreFlip] as `true`.
  ///
  /// A custom [atlasMaxX] and [atlasMaxY] can be provided in case you want to
  /// change the max size of [TiledAtlas] that [TiledComponent] creates
  /// internally.
  ///
  /// TiledComponent uses Flame's `SpriteBatch` to render the map. Which under
  /// the hood uses `Canvas.drawAtlas` calls to render the tiles. This behavior
  /// can be changed by setting `useAtlas` to `false`. This will make the map
  /// be rendered with `Canvas.drawImageRect` calls instead.
  ///
  /// Maps with a lot of tiles can be made cheaper to render by setting
  /// [chunkSize], for example to 16. The tiles are then split in chunks of that
  /// many tiles, and the chunks outside of the view are skipped. Infinite maps
  /// always do this. It works for every orientation of map, and for tiles that
  /// are taller than the cells. See [RenderableTiledMap.fromString] for the
  /// details.
  ///
  /// The tile objects of the object layers are only drawn when
  /// [renderTileObjects] is `true`.
  ///
  /// The parallax factors of the layers are calculated against the camera that
  /// renders the map, pass a [camera] to use a specific one instead.
  ///
  /// The paint that the tile layers are drawn with can be customized with
  /// [layerPaintFactory]. If that paint has a color filter it is used instead
  /// of the tint color of the layer.
  static Future<TiledComponent> load(
    String fileName,
    Vector2 destTileSize, {
    double? atlasMaxX,
    double? atlasMaxY,
    int? priority,
    bool? ignoreFlip,
    AssetBundle? bundle,
    CameraComponent? camera,
    Images? images,
    bool Function(Tileset)? tsxPackingFilter,
    bool useAtlas = true,
    Paint Function(double opacity)? layerPaintFactory,
    int? chunkSize,
    bool renderTileObjects = false,
    double atlasPackingSpacingX = 0,
    double atlasPackingSpacingY = 0,
    ComponentKey? key,
    String? package,
    String imagesDirectory = 'assets/images/',
  }) async {
    return TiledComponent(
      await RenderableTiledMap.fromFile(
        fileName,
        destTileSize,
        atlasMaxX: atlasMaxX,
        atlasMaxY: atlasMaxY,
        ignoreFlip: ignoreFlip,
        bundle: bundle,
        camera: camera,
        images: images,
        tsxPackingFilter: tsxPackingFilter,
        useAtlas: useAtlas,
        layerPaintFactory: layerPaintFactory,
        chunkSize: chunkSize,
        renderTileObjects: renderTileObjects,
        atlasPackingSpacingX: atlasPackingSpacingX,
        atlasPackingSpacingY: atlasPackingSpacingY,
        package: package,
        imagesDirectory: imagesDirectory,
      ),
      priority: priority,
      key: key,
    );
  }

  /// Computes the size of a map with the given properties when it is rendered
  /// with [destTileSize].
  ///
  /// The size of a hexagonal map also depends on its [hexSideLength], which is
  /// half of the size of the tile along the [staggerAxis] when it is not given.
  ///
  /// Staggered and hexagonal maps are bigger when some of their rows or columns
  /// are shifted. When there is only one, it is only shifted if the
  /// [staggerIndex] is [StaggerIndex.even].
  static Vector2 computeSize(
    MapOrientation? orientation,
    Vector2 destTileSize,
    int tileWidth,
    int tileHeight,
    int mapWidth,
    int mapHeight,
    StaggerAxis? staggerAxis, [
    int? hexSideLength,
    StaggerIndex? staggerIndex,
  ]) {
    if (orientation == null) {
      return NotifyingVector2.zero();
    }
    final xScale = destTileSize.x / tileWidth;
    final yScale = destTileSize.y / tileHeight;

    final tileScaled = Vector2(
      tileWidth * xScale,
      tileHeight * yScale,
    );

    final staggeredCount = staggerAxis == StaggerAxis.y ? mapHeight : mapWidth;
    final hasShiftedTiles =
        staggeredCount > 1 || staggerIndex == StaggerIndex.even;

    switch (orientation) {
      case MapOrientation.staggered:
        final shift = hasShiftedTiles ? tileScaled / 2 : Vector2.zero();
        return staggerAxis == StaggerAxis.y
            ? Vector2(
                tileScaled.x * mapWidth + shift.x,
                (mapHeight + 1) * (tileScaled.y / 2),
              )
            : Vector2(
                (mapWidth + 1) * (tileScaled.x / 2),
                tileScaled.y * mapHeight + shift.y,
              );

      case MapOrientation.hexagonal:
        final isStaggeredY = staggerAxis == StaggerAxis.y;
        final grid = HexagonalGrid(
          tileWidth: tileWidth,
          tileHeight: tileHeight,
          hexSideLength:
              hexSideLength ?? (isStaggeredY ? tileHeight : tileWidth) ~/ 2,
          staggerAxis: staggerAxis,
        );
        final shiftX = hasShiftedTiles ? grid.columnWidth : 0;
        final shiftY = hasShiftedTiles ? grid.rowHeight : 0;
        return isStaggeredY
            ? Vector2(
                (mapWidth * grid.tileWidth + shiftX) * xScale,
                (grid.tileHeight + (mapHeight - 1) * grid.rowHeight) * yScale,
              )
            : Vector2(
                (grid.tileWidth + (mapWidth - 1) * grid.columnWidth) * xScale,
                (mapHeight * grid.tileHeight + shiftY) * yScale,
              );

      case MapOrientation.isometric:
        final halfTile = tileScaled / 2;
        final dimensions = mapWidth + mapHeight;
        return halfTile..scale(dimensions.toDouble());

      case MapOrientation.orthogonal:
        return Vector2(
          mapWidth * tileScaled.x,
          mapHeight * tileScaled.y,
        );
    }
  }

  /// Returns a list of all the Atlases that were created for this component.
  ///
  /// This method is useful for debugging purposes as it allows developers to
  /// check how the tilesets were packed into the atlas.
  ///
  /// It returns a record with the Atlas key and its image.
  List<(String, Image)> atlases() {
    return tileMap.renderableLayers
        .whereType<FlameTileLayer>()
        .where((layer) => layer.tiledAtlas.atlas != null)
        .map((layer) {
          final image = layer.tiledAtlas.atlas;
          final key = layer.tiledAtlas.key;
          return (key, image!);
        })
        .fold<Map<String, (String, Image)>>(
          {},
          (previousValue, element) {
            previousValue.putIfAbsent(element.$1, () => element);
            return previousValue;
          },
        )
        .values
        .toList();
  }
}
