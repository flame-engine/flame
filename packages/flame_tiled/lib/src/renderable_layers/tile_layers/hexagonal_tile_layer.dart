import 'package:flame/extensions.dart';
import 'package:flame_tiled/flame_tiled.dart';
import 'package:flame_tiled/src/hexagonal_grid.dart';
import 'package:flame_tiled/src/mutable_rect.dart';
import 'package:flame_tiled/src/renderable_layers/tile_layers/tile_layer.dart';
import 'package:flame_tiled/src/tile_transform.dart';
import 'package:meta/meta.dart';

/// [HexagonalTileLayer] have hexagonal-shaped tiles and also its overall shape
/// is like a honeycomb.
@internal
class HexagonalTileLayer({
  required super.layer,
  required super.map,
  required super.destTileSize,
  required super.tiledAtlas,
  required super.animationFrames,
  required super.ignoreFlip,
  required super.layerPaintFactory,
  super.filterQuality,
  super.chunkSize,
}) extends FlameTileLayer {
  @override
  void cacheTiles() {
    final halfDestinationTile = destTileSize / 2;
    final grid = HexagonalGrid(
      tileWidth: map.tileWidth,
      tileHeight: map.tileHeight,
      hexSideLength: map.hexSideLength ?? 0,
      staggerAxis: map.staggerAxis,
    );
    final tileWidth = grid.tileWidth * scaleX;
    final tileHeight = grid.tileHeight * scaleY;
    final columnWidth = grid.columnWidth * scaleX;
    final rowHeight = grid.rowHeight * scaleY;
    final batch = tiledAtlas.batch;
    if (batch == null) {
      return;
    }

    var staggerY = 0.0;
    var staggerX = 0.0;
    // Hexagonal Pointy Tiles move down by a fractional amount.
    if (map.staggerAxis == StaggerAxis.y) {
      staggerY = rowHeight;
    } else if (map.staggerAxis == StaggerAxis.x) {
      // Hexagonal Flat Tiles move right by a fractional amount.
      staggerX = columnWidth;
    }

    for (final MapEntry(key: ty, value: tileRow) in tilesByWorldRow().entries) {
      // Hexagonal Pointy Tiles shift left and right depending on the row
      if (map.staggerAxis == StaggerAxis.y) {
        if ((ty.isOdd && map.staggerIndex == StaggerIndex.odd) ||
            (ty.isEven && map.staggerIndex == StaggerIndex.even)) {
          staggerX = columnWidth;
        } else {
          staggerX = 0.0;
        }
      }

      // When staggering in the X axis, we need to hold painting of "lower"
      // tiles (those with staggerY adjustments) otherwise they'll just get
      // painted over. See the second pass loop after tx.
      final xSecondPass = <TileTransform>[];

      for (final (tx, tileGid) in tileRow) {
        final tile = map.tileByGid(tileGid.tile)!;
        final tileset = map.tilesetByTileGId(tileGid.tile);
        final img = tile.image ?? tileset.image;
        if (img == null) {
          continue;
        }

        final imagePath = TiledAtlas.imagePath(tileset, img);
        if (!tiledAtlas.contains(imagePath)) {
          return;
        }

        final spriteOffset = tiledAtlas.offsets[imagePath]!;
        final src = MutableRect.fromRect(
          tileset
              .computeDrawRect(tile)
              .toRect()
              .translate(spriteOffset.dx, spriteOffset.dy),
        );

        // Hexagonal Flat tiles shift up and down as we move across the row.
        if (map.staggerAxis == StaggerAxis.x) {
          if ((tx.isOdd && map.staggerIndex == StaggerIndex.odd) ||
              (tx.isEven && map.staggerIndex == StaggerIndex.even)) {
            staggerY = rowHeight;
          } else {
            staggerY = 0.0;
          }
        }

        final flips = SimpleFlips.fromHexagonalFlips(tileGid.flips);
        late double offsetX;
        late double offsetY;

        // halfTile.x: shifts the map half a tile forward rather than
        //             lining up on at the center.
        // halfTile.y: shifts the map half a tile up from the bottom of the
        //             tile rather than lining up on at the center.
        // StaggerX/Y: Moves the tile forward/down depending on orientation.
        //  * stagger: Hexagonal tiles move down or right by only a fraction,
        //             which depends on the side length of the hexagon, for
        //             packing.
        if (map.staggerAxis == StaggerAxis.y) {
          offsetX = tx * tileWidth + staggerX + halfDestinationTile.x;
          offsetY = ty * staggerY + tileHeight - halfDestinationTile.y;
        } else {
          offsetX = tx * staggerX + halfDestinationTile.x;
          offsetY =
              ty * tileHeight + staggerY + tileHeight - halfDestinationTile.y;
        }

        offsetX += (tileset.tileOffset?.x ?? 0) * scaleX;
        offsetY += (tileset.tileOffset?.y ?? 0) * scaleY;

        final transform = tileTransform(
          src: src,
          flips: flips,
          offsetX: offsetX,
          offsetY: offsetY,
        );
        storeTransform(tx, ty, transform);
        // A second pass is only needed in the case of staggery.
        if (map.staggerAxis == StaggerAxis.x && staggerY > 0) {
          xSecondPass.add(TileTransform(tx, ty, src, transform, flips));
        } else {
          addTile(
            tx,
            ty,
            source: src,
            transform: transform,
            flip: shouldFlip(flips),
          );
        }
        if (tile.animation.isNotEmpty) {
          addAnimation(tile, tileset, src);
        }
      }

      for (final tile in xSecondPass) {
        addTile(
          tile.tx,
          tile.ty,
          source: tile.source,
          transform: tile.transform,
          flip: shouldFlip(tile.flip),
        );
      }
    }
  }
}
