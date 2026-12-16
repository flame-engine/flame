import 'dart:ui';

import 'package:flame/cache.dart';
import 'package:flame/flame.dart';
import 'package:flame/image_composition.dart';
import 'package:flame/sprite.dart';
import 'package:flame_tiled/src/rectangle_bin_packer.dart';
import 'package:flutter/foundation.dart';
import 'package:tiled/tiled.dart';

bool _defaultTilesetPackingFilter(Tileset _) => true;

/// Collapses the `.` and `..` segments of an asset [path].
String _normalizePath(String path) {
  final segments = <String>[];
  for (final segment in path.split('/')) {
    if (segment == '..' && segments.isNotEmpty && segments.last != '..') {
      segments.removeLast();
    } else if (segment != '.' && segment.isNotEmpty) {
      segments.add(segment);
    }
  }
  return segments.join('/');
}

/// One image atlas for all Tiled image sets in a map.
///
/// Please note that [TiledAtlas] should not be reused without [clone] as it may
/// have a different [batch] instance.
///
/// Track one atlas for all images in the Tiled map.
///
/// See [fromTiledMap] for asynchronous loading.
class TiledAtlas._({
  /// Single atlas for all renders.
  required final Image? atlas,

  /// Map of the [imagePath] of all source images to their new offset.
  required final Map<String, Offset> offsets,

  /// Image key for this atlas.
  required final String key,

  /// If SpriteBatch should use atlas or not.
  final bool useAtlas = true,
}) {
  /// The single batch operation for this atlas.
  final SpriteBatch? batch = atlas == null
      ? null
      : SpriteBatch(
          atlas,
          imageKey: key,
          useAtlas: useAtlas,
        );

  /// Creates a new, empty [SpriteBatch] that draws from the same image as
  /// [batch], or null if this atlas has no image.
  SpriteBatch? newBatch() => atlas == null
      ? null
      : SpriteBatch(
          atlas!,
          imageKey: key,
          useAtlas: useAtlas,
        );

  /// Returns whether or not this atlas contains the image with the given
  /// [imagePath].
  bool contains(String? imagePath) => offsets.containsKey(imagePath);

  /// The path of an [image] of the [tileset], relative to the images directory.
  ///
  /// Tiled writes an image source relative to the file that declares it, which
  /// for an external tileset is the `.tsx`, not the map. This means that the
  /// images of tilesets in different folders can have the same source.
  static String imagePath(Tileset tileset, TiledImage image) {
    final tilesetSource = tileset.source ?? '';
    final tilesetDirectory = tilesetSource.substring(
      0,
      tilesetSource.lastIndexOf('/') + 1,
    );
    return tilesetDirectory.isEmpty
        ? image.source!
        : _normalizePath('$tilesetDirectory${image.source!}');
  }

  /// Create a new atlas from this object with the intent of getting a new
  /// [SpriteBatch].
  TiledAtlas clone() => TiledAtlas._(
    atlas: atlas?.clone(),
    offsets: offsets,
    key: key,
    useAtlas: useAtlas,
  );

  /// Maps of tilesets compiled to [TiledAtlas].
  ///
  /// This is recommended to be cleared on test setup. Otherwise it
  /// could lead to unexpected behavior.
  @visibleForTesting
  static final atlasMap = <String, TiledAtlas>{};

  @visibleForTesting
  static String atlasKey(Iterable<String> imagePaths) {
    if (imagePaths.length == 1) {
      return imagePaths.first;
    }

    final files = ([...imagePaths]..sort()).join(',');
    return 'atlas{$files}';
  }

  /// Collect images that we'll use in tiles - exclude image layers.
  static Set<(String, TiledImage)> _onlyTileImages(
    TiledMap map,
    bool Function(Tileset) filter,
  ) {
    final imageSet = <(String, TiledImage)>{};
    for (var i = 0; i < map.tilesets.length; ++i) {
      // Skip tilesets that don't match the filter.
      if (!filter(map.tilesets[i])) {
        continue;
      }
      final tileset = map.tilesets[i];
      final image = tileset.image;
      if (image?.source != null) {
        imageSet.add((imagePath(tileset, image!), image));
      }
      for (var j = 0; j < map.tilesets[i].tiles.length; ++j) {
        final tileset = map.tilesets[i];
        final image = tileset.tiles[j].image;
        if (image?.source != null) {
          imageSet.add((imagePath(tileset, image!), image));
        }
      }
    }
    return imageSet;
  }

  /// Loads all the tileset images for the [map] into one [TiledAtlas].
  ///
  /// {@macro tiled_images_directory}
  static Future<TiledAtlas> fromTiledMap(
    TiledMap map, {
    double? maxX,
    double? maxY,
    Images? images,
    bool Function(Tileset)? tsxPackingFilter,
    bool useAtlas = true,
    double spacingX = 0,
    double spacingY = 0,
    String? package,
    String imagesDirectory = 'assets/images/',
  }) async {
    final tilesetImageList = _onlyTileImages(
      map,
      tsxPackingFilter ?? _defaultTilesetPackingFilter,
    ).toList();

    if (tilesetImageList.isEmpty) {
      // so this map has no tiles... Ok.
      return TiledAtlas._(
        atlas: null,
        offsets: {},
        key: 'atlas{empty}',
        useAtlas: useAtlas,
      );
    }

    final imagesInstance = images ?? Flame.images;

    final imageList = tilesetImageList.map((e) => e.$2).toList();

    final key =
        '$imagesDirectory${atlasKey(tilesetImageList.map((e) => e.$1))}';
    if (atlasMap.containsKey(key)) {
      return atlasMap[key]!.clone();
    }

    if (imageList.length == 1) {
      final path = tilesetImageList.first.$1;
      // The map contains one image, so its either an atlas already, or a
      // really boring map.
      final image = (await imagesInstance.load(
        _normalizePath('$imagesDirectory$path'),
        package: package,
      )).clone();

      // There could be a special case that a concurrent call to this method
      // passes the check `if (atlasMap.containsKey(key))` due to the async call
      // inside this block. So, instance should always be recreated within this
      // block to prevent unintended reuse.
      return atlasMap[key] = TiledAtlas._(
        atlas: image,
        offsets: {path: Offset.zero},
        key: key,
        useAtlas: useAtlas,
      );
    }

    /// Note: Chrome on Android has a maximum texture size of 4096x4096. kIsWeb
    /// is used to select the smaller texture and might overflow. Consider using
    /// smaller textures for web targets, or, pack your own atlas.
    final bin = RectangleBinPacker(
      maxX ?? (kIsWeb ? 4096 : 8192),
      maxY ?? (kIsWeb ? 4096 : 8192),
    );
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);

    final offsetMap = <String, Offset>{};

    var pictureRect = Rect.zero;

    imageList.sort((b, a) {
      final height = a.height! - b.height!;
      return height != 0 ? height : a.width! - b.width!;
    });

    // parallelize the download of images.
    await Future.wait([
      ...tilesetImageList.map(
        (entry) => imagesInstance.load(
          _normalizePath('$imagesDirectory${entry.$1}'),
          package: package,
        ),
      ),
    ]);

    final emptyPaint = Paint()
      ..isAntiAlias = false
      ..filterQuality = FilterQuality.none;
    for (final (path, _) in tilesetImageList) {
      final image = await imagesInstance.load(
        _normalizePath('$imagesDirectory$path'),
        package: package,
      );
      final rect = bin.pack(
        image.width.toDouble() + spacingX,
        image.height.toDouble() + spacingY,
      );

      pictureRect = pictureRect.expandToInclude(rect);

      final offset = offsetMap[path] = Offset(
        rect.left - spacingX,
        rect.top - spacingY,
      );

      canvas.drawImage(image, offset, emptyPaint);
    }
    final picture = recorder.endRecording();
    final image = await picture.toImageSafe(
      pictureRect.width.toInt(),
      pictureRect.height.toInt(),
    );
    (images ?? Flame.images).add(key, image);
    return atlasMap[key] = TiledAtlas._(
      atlas: image,
      offsets: offsetMap,
      key: key,
      useAtlas: useAtlas,
    );
  }

  /// Clears images cached in `TiledAtlas`
  ///
  /// If you called `Flame.images.clearCache()` you also need to call this
  /// function to clear disposed images from tiled cache.
  static void clearCache() {
    atlasMap.clear();
  }
}
