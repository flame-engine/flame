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

  // opaque_quarters.png has 32x32 pixels, with another color in each quarter.
  // Gid 1 to 4 are its quarters, and gid 5 is its upper half.
  String tilesets({String attributes = '', String content = ''}) =>
      '''
<tileset firstgid="1" name="quarters" tilewidth="16" tileheight="16" tilecount="4" columns="2" $attributes>
 $content
 <image source="opaque_quarters.png" width="32" height="32"/>
</tileset>
<tileset firstgid="5" name="half" tilewidth="32" tileheight="16" tilecount="2" columns="1">
 <image source="opaque_quarters.png" width="32" height="32"/>
</tileset>''';

  Future<RenderableTiledMap> load(
    String layers, {
    String orientation = 'orthogonal',
    String? tileset,
    double destTileSize = 16,
    bool renderTileObjects = true,
  }) {
    final bundle = TestAssetBundle(
      imageNames: ['opaque_quarters.png'],
      stringNames: [],
    );
    return RenderableTiledMap.fromString(
      '''
<map version="1.10" orientation="$orientation" renderorder="right-down" width="6" height="6" tilewidth="16" tileheight="16" infinite="0">
${tileset ?? tilesets()}
$layers
</map>''',
      Vector2.all(destTileSize),
      bundle: bundle,
      images: Images(bundle: bundle),
      renderTileObjects: renderTileObjects,
    );
  }

  String objects(String content, {String attributes = ''}) =>
      '<objectgroup id="1" name="objects" $attributes>$content</objectgroup>';

  const size = 192;

  Future<Uint8List> render(
    RenderableTiledMap map, {
    double scale = 1,
    Rect? clip,
  }) async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)..scale(scale);
    if (clip != null) {
      canvas.clipRect(clip);
    }
    map.renderTree(canvas);
    final image = await recorder.endRecording().toImageSafe(size, size);
    final data = await image.toByteData(
      format: ImageByteFormat.rawStraightRgba,
    );
    return data!.buffer.asUint8List();
  }

  Color colorAt(Uint8List pixels, int x, int y) {
    final i = (y * size + x) * 4;
    return Color.fromARGB(
      pixels[i + 3],
      pixels[i],
      pixels[i + 1],
      pixels[i + 2],
    );
  }

  /// The area that has been painted.
  Rect? paintedArea(Uint8List pixels) {
    Rect? area;
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        if (pixels[(y * size + x) * 4 + 3] != 0) {
          final pixel = Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1);
          area = area?.expandToInclude(pixel) ?? pixel;
        }
      }
    }
    return area;
  }

  Future<Rect?> areaOf(
    String object, {
    String orientation = 'orthogonal',
    String? tileset,
  }) async => paintedArea(
    await render(
      await load(objects(object), orientation: orientation, tileset: tileset),
    ),
  );

  group('tile objects', () {
    const object =
        '<object id="1" gid="1" x="48" y="64" width="16" height="16"/>';

    test('are not rendered by default', () async {
      final map = await load(objects(object), renderTileObjects: false);
      expect(paintedArea(await render(map)), isNull);
    });

    test('are rendered above their position, in their own size', () async {
      expect(await areaOf(object), const Rect.fromLTWH(48, 48, 16, 16));
      expect(
        await areaOf(
          '<object id="1" gid="1" x="41" y="90" width="30" height="50"/>',
        ),
        const Rect.fromLTWH(41, 40, 30, 50),
      );
    });

    test('other objects are not rendered', () async {
      expect(
        await areaOf(
          '<object id="1" x="48" y="48" width="16" height="16"/>'
          ' <object id="2" x="48" y="48"><point/></object>',
        ),
        isNull,
      );
    });

    test('hidden objects are not rendered', () async {
      expect(await areaOf(object.replaceFirst('/>', ' visible="0"/>')), isNull);
    });

    for (final (alignment, area) in [
      ('topleft', const Rect.fromLTWH(80, 80, 20, 40)),
      ('top', const Rect.fromLTWH(70, 80, 20, 40)),
      ('topright', const Rect.fromLTWH(60, 80, 20, 40)),
      ('left', const Rect.fromLTWH(80, 60, 20, 40)),
      ('center', const Rect.fromLTWH(70, 60, 20, 40)),
      ('right', const Rect.fromLTWH(60, 60, 20, 40)),
      ('bottomleft', const Rect.fromLTWH(80, 40, 20, 40)),
      ('bottom', const Rect.fromLTWH(70, 40, 20, 40)),
      ('bottomright', const Rect.fromLTWH(60, 40, 20, 40)),
    ]) {
      test('follow the $alignment alignment of the tileset', () async {
        expect(
          await areaOf(
            '<object id="1" gid="1" x="80" y="80" width="20" height="40"/>',
            tileset: tilesets(attributes: 'objectalignment="$alignment"'),
          ),
          area,
        );
      });
    }

    test('rotate clockwise around their position', () async {
      expect(
        await areaOf(
          '<object id="1" gid="1" x="80" y="80" width="20" height="40" rotation="90"/>',
        ),
        const Rect.fromLTWH(80, 80, 40, 20),
      );
    });

    test('stretch the offset of the tileset', () async {
      expect(
        await areaOf(
          '<object id="1" gid="1" x="80" y="80" width="32" height="48"/>',
          tileset: tilesets(content: '<tileoffset x="4" y="8"/>'),
        ),
        const Rect.fromLTWH(88, 56, 32, 48),
      );
    });

    test('are placed along the axes of the tiles of isometric maps', () async {
      // The top corner of the map is at 48, and the tile (2, 1) is half a tile
      // to the right of it and one and a half tiles below it.
      expect(
        await areaOf(
          '<object id="1" gid="1" x="32" y="16" width="16" height="16"/>',
          orientation: 'isometric',
        ),
        const Rect.fromLTWH(48, 8, 16, 16),
      );
    });

    for (final flips in List.generate(8, (i) => i)) {
      test('are flipped like the tiles of a tile layer ($flips)', () async {
        final gid = 5 | flips << 29;
        final empty = List.filled(6, 0).join(',');
        final tile = await load('''
<layer id="1" name="tiles" width="6" height="6">
 <data encoding="csv">$empty,$empty,$empty,0,0,$gid,0,0,0,$empty,$empty</data>
</layer>''');
        final object = await load(
          objects(
            '<object id="1" gid="$gid" x="32" y="64" width="32" height="16"/>',
          ),
        );

        final pixels = await render(object);
        expect(paintedArea(pixels), isNotNull);
        expect(pixels, await render(tile));
      });
    }

    test('are scaled like the tiles', () async {
      final content = objects(
        '<object id="1" gid="5" x="20" y="60" width="40" height="24" rotation="90"/>',
        attributes: 'offsetx="8" offsety="4"',
      );
      final original = await render(await load(content), scale: 2);
      final scaled = await render(await load(content, destTileSize: 32));

      expect(paintedArea(original), isNotNull);
      expect(scaled, original);
    });

    test('have the opacity and the tint of the layer', () async {
      final original = colorAt(
        await render(await load(objects(object))),
        56,
        56,
      );
      final color = colorAt(
        await render(
          await load(
            objects(object, attributes: 'opacity="0.5" tintcolor="#804020"'),
          ),
        ),
        56,
        56,
      );

      expect(color.a, closeTo(0.5, 0.02));
      expect(color.r, closeTo(original.r * 0x80 / 255, 0.02));
      expect(color.g, closeTo(original.g * 0x40 / 255, 0.02));
      expect(color.b, closeTo(original.b * 0x20 / 255, 0.02));
    });

    test('are sorted by their y, unless the order is manual', () async {
      // The first object is in front of the second one only when it is sorted.
      const front =
          '<object id="1" gid="1" x="48" y="70" width="32" height="32"/>';
      const back =
          '<object id="2" gid="4" x="48" y="64" width="32" height="32"/>';
      final first = colorAt(await render(await load(objects(front))), 56, 56);
      final second = colorAt(await render(await load(objects(back))), 56, 56);
      expect(first, isNot(second));

      final sorted = await load(objects('$front$back'));
      final manual = await load(
        objects('$front$back', attributes: 'draworder="index"'),
      );
      expect(colorAt(await render(sorted), 56, 56), first);
      expect(colorAt(await render(manual), 56, 56), second);
    });

    test('are animated', () async {
      final map = await load(
        objects(object),
        tileset: tilesets(
          content:
              '<tile id="0"><animation><frame tileid="0" duration="100"/>'
              ' <frame tileid="3" duration="100"/></animation></tile>',
        ),
      );
      final other = await load(
        objects(object.replaceFirst('gid="1"', 'gid="4"')),
      );
      final first = await render(map);
      map.updateTree(0.15);
      // The animations of a layer follow the frames that the map updated.
      map.updateTree(0);
      final second = await render(map);

      expect(second, isNot(first));
      expect(second, await render(other));
    });

    test('are only skipped when they are out of view', () async {
      const view = Rect.fromLTWH(60, 60, 40, 40);
      final map = await load(objects(object), destTileSize: 24);
      final layer = map.renderableLayers.single;
      final tileObject = (layer.layer as ObjectGroup).objects.single;

      Future<Uint8List> renderLayer({required bool canCull}) async {
        layer.updateView(Vector2.zero(), view, canCull: canCull);
        final recorder = PictureRecorder();
        layer.renderTree(Canvas(recorder)..clipRect(view));
        final image = await recorder.endRecording().toImageSafe(size, size);
        return (await image.toByteData())!.buffer.asUint8List();
      }

      for (var x = 10.0; x < 90; x += 8) {
        for (var y = 10.0; y < 90; y += 8) {
          tileObject
            ..x = x
            ..y = y
            ..rotation = x + y;
          layer.refreshCache();
          expect(
            await renderLayer(canCull: true),
            await renderLayer(canCull: false),
          );
        }
      }
    });
  });
}
