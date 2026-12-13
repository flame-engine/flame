import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/cache.dart';
import 'package:flame/extensions.dart';
import 'package:flame_tiled/flame_tiled.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_asset_bundle.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(TiledAtlas.atlasMap.clear);

  Future<RenderableTiledMap> load(
    String content,
    double destTileSize, {
    String orientation = 'orientation="orthogonal"',
  }) {
    final bundle = TestAssetBundle(
      imageNames: ['opaque_quarters.png'],
      stringNames: [],
    );
    return RenderableTiledMap.fromString(
      '''
<map version="1.10" $orientation renderorder="right-down" width="6" height="6" tilewidth="16" tileheight="16" infinite="0">
$content
</map>''',
      Vector2.all(destTileSize),
      bundle: bundle,
      images: Images(bundle: bundle),
    );
  }

  Future<Uint8List> render(RenderableTiledMap map, {double scale = 1}) async {
    final recorder = PictureRecorder();
    map.renderTree(Canvas(recorder)..scale(scale));
    final image = await recorder.endRecording().toImageSafe(256, 256);
    final data = (await image.toByteData())!;
    return data.buffer.asUint8List();
  }

  // A map that is loaded with tiles of twice the size has to look the same as
  // the map in its original size when it is drawn at twice the scale.
  Future<void> expectScalesUniformly(
    String content, {
    String orientation = 'orientation="orthogonal"',
  }) async {
    final original = await render(
      await load(content, 16, orientation: orientation),
      scale: 2,
    );
    final scaled = await render(
      await load(content, 32, orientation: orientation),
    );

    expect(original.any((byte) => byte != 0), isTrue);
    expect(scaled, original);
  }

  for (final (name, attributes) in [
    ('', 'offsetx="8" offsety="4"'),
    ('that repeats ', 'offsetx="8" offsety="4" repeatx="1" repeaty="1"'),
  ]) {
    test('an image layer ${name}is scaled like the tiles', () async {
      await expectScalesUniformly('''
<imagelayer id="1" name="image" $attributes>
 <image source="opaque_quarters.png" width="32" height="32"/>
</imagelayer>''');
    });
  }

  for (final (name, orientation) in [
    ('orthogonal', 'orientation="orthogonal"'),
    ('isometric', 'orientation="isometric"'),
    (
      'staggered',
      'orientation="staggered" staggeraxis="y" staggerindex="odd"',
    ),
    (
      'hexagonal',
      'orientation="hexagonal" hexsidelength="8" staggeraxis="y" '
          'staggerindex="odd"',
    ),
  ]) {
    test('the tile offset of an $name map is scaled', () async {
      final row = List.filled(6, 0).join(',');
      await expectScalesUniformly(orientation: orientation, '''
<tileset firstgid="1" name="t" tilewidth="16" tileheight="16" tilecount="4" columns="2">
 <tileoffset x="4" y="8"/>
 <image source="opaque_quarters.png" width="32" height="32"/>
</tileset>
<layer id="1" name="tiles" width="6" height="6">
 <data encoding="csv">$row,0,0,1,2,0,0,0,0,3,4,0,0,$row,$row,$row</data>
</layer>''');
    });
  }
}
