import 'package:collection/collection.dart';
import 'package:flame/extensions.dart';
import 'package:flame_tiled/src/mutable_rect.dart';
import 'package:flame_tiled/src/tile_atlas.dart';
import 'package:tiled/tiled.dart';

/// Records a single animation for tile on a layer.
///
/// This works because SpriteBatch holds a list of [Rect]. Those rectangles
/// are usually immutable, but flame_tile uses a mutable rectangle to update
/// the offsets in the image atlas.
class TileAnimation(
  /// Rectangle that gets updated for each new frame in the animation.
  final MutableRect batchedSource,

  /// Frames of the animation loop.
  final TileFrames frames,
) {
  /// Current frame counter.
  int frame = 0;

  void update(double dt) {
    if (frame != frames.frame) {
      frame = frames.frame;
      batchedSource.copy(frames.sources[frame]);
    }
  }
}

/// Records the list of frames for a tile so that it can be reused.
class TileFrames(
  /// Rectangles for each frame in the animation.
  final List<Rect> sources,

  /// Duration, in seconds, for each frame in the animation.
  final List<double> durations,
) {
  /// The frames of the animation of [tile], with their areas in the [atlas].
  factory TileFrames.of(Tile tile, Tileset tileset, TiledAtlas atlas) {
    final sources = <Rect>[];
    final durations = <double>[];
    for (final frame in tile.animation) {
      // Tile ids are not list indices: an image collection tileset can
      // have gaps in its ids after tiles are removed in Tiled.
      final newTile = tileset.tiles.firstWhereOrNull(
        (candidate) => candidate.localId == frame.tileId,
      );
      if (newTile == null) {
        continue;
      }
      final image = newTile.image ?? tileset.image;
      if (image?.source == null) {
        continue;
      }
      final imagePath = TiledAtlas.imagePath(tileset, image!);
      if (!atlas.contains(imagePath)) {
        continue;
      }

      final offset = atlas.offsets[imagePath]!;
      sources.add(tileset.computeDrawRect(newTile).toRect().shift(offset));
      durations.add(frame.duration / 1000);
    }
    return TileFrames(sources, durations);
  }

  /// Current frame lifetime.
  double frameTime = 0.0;

  /// Current frame counter for all frames sharing this animation.
  int frame = 0;

  void update(double dt) {
    frameTime += dt;

    // Track really long jank by skipping ahead.
    while (durations[frame] <= frameTime) {
      final currentFrameTime = durations[frame];
      frame = (frame + 1) % durations.length;
      // We still have time to add to this, even if we're late.
      frameTime = frameTime - currentFrameTime;
    }
  }
}
