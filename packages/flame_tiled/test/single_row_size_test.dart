import 'dart:ui';

import 'package:flame/cache.dart';
import 'package:flame/extensions.dart';
import 'package:flame_tiled/flame_tiled.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_asset_bundle.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(TiledAtlas.atlasMap.clear);

  /// Loads a map that is filled with opaque tiles of 16x16 pixels.
  Future<RenderableTiledMap> load(
    String attributes,
    int width,
    int height,
    double destTileSize,
  ) {
    final bundle = TestAssetBundle(
      imageNames: ['opaque_quarters.png'],
      stringNames: [],
    );
    final cells = List.filled(width * height, 1);
    return RenderableTiledMap.fromString(
      '''
<map version="1.10" renderorder="right-down" width="$width" height="$height" tilewidth="16" tileheight="16" infinite="0" $attributes>
<tileset firstgid="1" name="t" tilewidth="16" tileheight="16" tilecount="4" columns="2">
 <image source="opaque_quarters.png" width="32" height="32"/>
</tileset>
<layer id="1" name="tiles" width="$width" height="$height">
 <data encoding="csv">${cells.join(',')}</data>
</layer>
</map>''',
      Vector2.all(destTileSize),
      bundle: bundle,
      images: Images(bundle: bundle),
    );
  }

  /// The bottom right corner of the area that [map] paints.
  Future<Vector2> paintedExtent(RenderableTiledMap map) async {
    const size = 160;
    final recorder = PictureRecorder();
    map.renderTree(Canvas(recorder));
    final image = await recorder.endRecording().toImageSafe(size, size);
    final bytes = (await image.toByteData())!.buffer.asUint8List();
    final extent = Vector2.zero();
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        if (bytes[(y * size + x) * 4 + 3] != 0) {
          extent.x = extent.x < x + 1 ? x + 1 : extent.x;
          extent.y = extent.y < y + 1 ? y + 1 : extent.y;
        }
      }
    }
    return extent;
  }

  for (final orientation in ['staggered', 'hexagonal']) {
    for (final (axis, index, width, height, size) in [
      ('y', 'odd', 3, 1, Vector2(48, 16)),
      ('y', 'even', 3, 1, Vector2(56, 16)),
      ('x', 'odd', 1, 3, Vector2(16, 48)),
      ('x', 'even', 1, 3, Vector2(16, 56)),
    ]) {
      for (final scale in [1.0, 2.0]) {
        test('size of a $orientation map of ${width}x$height tiles, '
            'stagger $axis $index, scale $scale', () async {
          final map = await load(
            'orientation="$orientation" hexsidelength="8" '
            'staggeraxis="$axis" staggerindex="$index"',
            width,
            height,
            16 * scale,
          );
          expect(map.size, size * scale);
          expect(await paintedExtent(map), map.size);
        });
      }
    }
  }
}
