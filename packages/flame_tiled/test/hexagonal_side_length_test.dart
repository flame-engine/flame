import 'dart:ui';

import 'package:flame/cache.dart';
import 'package:flame/extensions.dart';
import 'package:flame_tiled/flame_tiled.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_asset_bundle.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(TiledAtlas.atlasMap.clear);

  /// Loads a map of 6x6 tiles of 16x16 pixels, where the only tile that is not
  /// empty is the one in the fourth column and the fourth row.
  Future<RenderableTiledMap> load(String attributes, double destTileSize) {
    final bundle = TestAssetBundle(
      imageNames: ['opaque_quarters.png'],
      stringNames: [],
    );
    final cells = List.filled(36, 0)..[3 * 6 + 3] = 1;
    return RenderableTiledMap.fromString(
      '''
<map version="1.10" orientation="hexagonal" renderorder="right-down" width="6" height="6" tilewidth="16" tileheight="16" infinite="0" $attributes>
<tileset firstgid="1" name="t" tilewidth="16" tileheight="16" tilecount="4" columns="2">
 <image source="opaque_quarters.png" width="32" height="32"/>
</tileset>
<layer id="1" name="tiles" width="6" height="6">
 <data encoding="csv">${cells.join(',')}</data>
</layer>
</map>''',
      Vector2.all(destTileSize),
      bundle: bundle,
      images: Images(bundle: bundle),
    );
  }

  /// The area that [map] paints.
  Future<Rect> paintedArea(RenderableTiledMap map) async {
    const size = 256;
    final recorder = PictureRecorder();
    map.renderTree(Canvas(recorder));
    final image = await recorder.endRecording().toImageSafe(size, size);
    final bytes = (await image.toByteData())!.buffer.asUint8List();
    Rect? area;
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        if (bytes[(y * size + x) * 4 + 3] != 0) {
          final pixel = Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1);
          area = area?.expandToInclude(pixel) ?? pixel;
        }
      }
    }
    return area!;
  }

  // The expected values are the ones of the images that Tiled exports.
  for (final (staggerAxis, staggerIndex, sideLength, position, size) in [
    ('y', 'odd', 0, const Offset(56, 24), Vector2(104, 56)),
    ('y', 'odd', 4, const Offset(56, 30), Vector2(104, 66)),
    ('y', 'even', 4, const Offset(48, 30), Vector2(104, 66)),
    ('y', 'odd', 8, const Offset(56, 36), Vector2(104, 76)),
    ('y', 'odd', 12, const Offset(56, 42), Vector2(104, 86)),
    ('x', 'odd', 0, const Offset(24, 56), Vector2(56, 104)),
    ('x', 'odd', 4, const Offset(30, 56), Vector2(66, 104)),
    ('x', 'even', 4, const Offset(30, 48), Vector2(66, 104)),
    ('x', 'odd', 8, const Offset(36, 56), Vector2(76, 104)),
    ('x', 'odd', 12, const Offset(42, 56), Vector2(86, 104)),
  ]) {
    final attributes =
        'hexsidelength="$sideLength" staggeraxis="$staggerAxis" '
        'staggerindex="$staggerIndex"';

    test('tiles are placed like in Tiled with $attributes', () async {
      final map = await load(attributes, 16);
      expect(await paintedArea(map), position & const Size(16, 16));
      expect(map.size, size);
    });

    test('tiles are placed like in Tiled when scaled, $attributes', () async {
      final map = await load(attributes, 32);
      expect(await paintedArea(map), position * 2 & const Size(32, 32));
      expect(map.size, size * 2);
    });
  }

  test('a map without a side length has no straight sides', () async {
    final map = await load('staggeraxis="y" staggerindex="odd"', 16);
    expect(await paintedArea(map), const Rect.fromLTWH(56, 24, 16, 16));
    expect(map.size, Vector2(104, 56));
  });
}
