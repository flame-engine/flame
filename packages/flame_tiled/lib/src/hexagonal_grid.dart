import 'package:meta/meta.dart';
import 'package:tiled/tiled.dart';

/// The distances between the tiles of a hexagonal map, in the pixels of the
/// map.
///
/// The rows of a hexagonal map (or its columns, when the map is staggered along
/// the X axis) overlap by the slanted part of the tile. How much that is
/// depends on the length of the straight sides of the hexagon, which is the
/// [TiledMap.hexSideLength].
///
/// For reference, this is the same as `HexagonalRenderer::RenderParams` in
/// Tiled, which also rounds the distances to whole pixels.
@internal
class HexagonalGrid({
  required final int _tileWidth,
  required final int _tileHeight,
  required final int _hexSideLength,
  required final StaggerAxis? _staggerAxis,
}) {
  late final int _sideLengthX = _staggerAxis == StaggerAxis.y
      ? 0
      : _hexSideLength;
  late final int _sideLengthY = _staggerAxis == StaggerAxis.y
      ? _hexSideLength
      : 0;
  late final int _sideOffsetX = (_tileWidth - _sideLengthX) ~/ 2;
  late final int _sideOffsetY = (_tileHeight - _sideLengthY) ~/ 2;

  /// The distance between two columns when they are staggered along the X axis,
  /// or how far a staggered row is shifted to the right.
  late final int columnWidth = _sideOffsetX + _sideLengthX;

  /// The distance between two rows when they are staggered along the Y axis, or
  /// how far a staggered column is shifted down.
  late final int rowHeight = _sideOffsetY + _sideLengthY;

  /// The width of a tile, which can be a pixel less than in the map since both
  /// of its slanted parts have the same whole number of pixels.
  late final int tileWidth = columnWidth + _sideOffsetX;

  /// The height of a tile, which can be a pixel less than in the map since both
  /// of its slanted parts have the same whole number of pixels.
  late final int tileHeight = rowHeight + _sideOffsetY;
}
