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

  const tileset = '''
<tileset firstgid="1" name="t" tilewidth="16" tileheight="16" tilecount="4" columns="2">
 <image source="opaque_quarters.png" width="32" height="32"/>
</tileset>''';

  String tileLayer(String attributes) =>
      '''
<layer id="2" name="tiles" width="2" height="2" $attributes>
 <data encoding="csv">1,2,3,4</data>
</layer>''';

  String imageLayer(String attributes) =>
      '''
<imagelayer id="2" name="image" $attributes>
 <image source="opaque_quarters.png" width="32" height="32"/>
</imagelayer>''';

  Future<RenderableTiledMap> load(
    String layers, {
    Paint Function(double opacity)? layerPaintFactory,
    bool useAtlas = true,
  }) {
    final bundle = TestAssetBundle(
      imageNames: ['opaque_quarters.png'],
      stringNames: [],
    );
    return RenderableTiledMap.fromString(
      '''
<map version="1.10" orientation="orthogonal" renderorder="right-down" width="2" height="2" tilewidth="16" tileheight="16" infinite="0">
$tileset
$layers
</map>''',
      Vector2.all(16),
      bundle: bundle,
      images: Images(bundle: bundle),
      layerPaintFactory: layerPaintFactory,
      useAtlas: useAtlas,
    );
  }

  /// The colors in the center of the four tiles.
  Future<List<Color>> colors(RenderableTiledMap map) async {
    final recorder = PictureRecorder();
    map.renderTree(Canvas(recorder));
    final image = await recorder.endRecording().toImageSafe(32, 32);
    final data = (await image.toByteData(
      format: ImageByteFormat.rawStraightRgba,
    ))!;
    return [
      for (final (x, y) in [(8, 8), (24, 8), (8, 24), (24, 24)])
        () {
          final i = (y * 32 + x) * 4;
          return Color.fromARGB(
            data.getUint8(i + 3),
            data.getUint8(i),
            data.getUint8(i + 1),
            data.getUint8(i + 2),
          );
        }(),
    ];
  }

  void expectTinted(List<Color> actual, List<Color> original, Color tint) {
    for (final (i, color) in original.indexed) {
      expect(actual[i].a, closeTo(color.a * tint.a, 0.02));
      expect(actual[i].r, closeTo(color.r * tint.r, 0.02));
      expect(actual[i].g, closeTo(color.g * tint.g, 0.02));
      expect(actual[i].b, closeTo(color.b * tint.b, 0.02));
    }
  }

  group('layer tint color', () {
    for (final (name, layer) in [
      ('tile layer', tileLayer),
      ('image layer', imageLayer),
    ]) {
      test('multiplies the colors of a $name', () async {
        final original = await colors(await load(layer('')));
        final tinted = await colors(await load(layer('tintcolor="#804020"')));

        expectTinted(tinted, original, const Color(0xFF804020));
        expect(tinted, isNot(original));
      });

      test('is multiplied by the tint of the groups of a $name', () async {
        final original = await colors(await load(layer('')));
        final map = await load(
          '<group id="1" name="group" tintcolor="#ff8080">'
          '${layer('tintcolor="#80ff80"')}</group>',
        );

        expectTinted(
          await colors(map),
          original,
          const Color(0xFF808040),
        );
      });

      test('keeps the opacity of a $name', () async {
        final original = await colors(await load(layer('')));
        final map = await load(layer('opacity="0.5" tintcolor="#80804020"'));

        // Half from the opacity, and half from the alpha of the tint.
        expectTinted(await colors(map), original, const Color(0x40804020));
      });
    }

    test('tints the tiles without an atlas', () async {
      final original = await colors(await load(tileLayer('')));
      final map = await load(
        tileLayer('tintcolor="#804020"'),
        useAtlas: false,
      );

      expectTinted(await colors(map), original, const Color(0xFF804020));
    });

    test('is kept when the opacity changes', () async {
      final original = await colors(await load(tileLayer('')));
      final map = await load(tileLayer('tintcolor="#804020"'));
      map.setLayerOpacity(0, opacity: 0.5);

      expectTinted(await colors(map), original, const Color(0x80804020));
    });

    test('reuses the tinted paint when the opacity changes', () async {
      final map = await load(tileLayer('tintcolor="#804020"'));
      final canvas = _PaintCanvas();

      map.renderTree(canvas);
      map.setLayerOpacity(0, opacity: 0.5);
      map.renderTree(canvas);

      expect(canvas.paints, hasLength(2));
      expect(canvas.paints.last, same(canvas.paints.first));
      expect(canvas.paints.last.color.a, closeTo(0.5, 0.01));
    });

    test('keeps the properties of the paint of the factory', () async {
      final paint = Paint()
        ..color = const Color(0x80FFFFFF)
        ..blendMode = BlendMode.plus
        ..filterQuality = FilterQuality.medium
        ..isAntiAlias = false
        ..invertColors = true
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2)
        ..imageFilter = ImageFilter.blur(sigmaX: 2)
        ..shader = Gradient.linear(
          Offset.zero,
          const Offset(32, 0),
          const [Color(0xFFFF0000), Color(0xFF0000FF)],
        );
      final map = await load(
        tileLayer('tintcolor="#804020"'),
        layerPaintFactory: (_) => paint,
      );
      final canvas = _PaintCanvas();
      map.renderTree(canvas);

      final tinted = canvas.paints.single;
      expect(tinted.colorFilter, isNotNull);
      expect(tinted.color, paint.color);
      expect(tinted.blendMode, paint.blendMode);
      expect(tinted.filterQuality, paint.filterQuality);
      expect(tinted.isAntiAlias, paint.isAntiAlias);
      expect(tinted.invertColors, paint.invertColors);
      expect(tinted.maskFilter, paint.maskFilter);
      expect(tinted.imageFilter, paint.imageFilter);
      expect(tinted.shader, paint.shader);
    });

    test('does not change the paint of the factory', () async {
      final paint = Paint();
      final map = await load(
        tileLayer('tintcolor="#804020"'),
        layerPaintFactory: (_) => paint,
      );
      await colors(map);

      expect(paint.colorFilter, isNull);
    });

    test('does not replace a color filter of the factory', () async {
      final original = await colors(await load(tileLayer('')));
      final map = await load(
        tileLayer('tintcolor="#804020"'),
        layerPaintFactory: (_) => Paint()
          ..colorFilter = const ColorFilter.mode(
            Color(0xFF00FF00),
            BlendMode.modulate,
          ),
      );

      expectTinted(await colors(map), original, const Color(0xFF00FF00));
    });
  });
}

/// Collects the paints that the tiles are drawn with.
class _PaintCanvas() extends Fake implements Canvas {
  final paints = <Paint>[];

  @override
  void save() {}

  @override
  void restore() {}

  @override
  void translate(double dx, double dy) {}

  @override
  void transform(Float64List matrix4) {}

  @override
  void drawAtlas(
    Image atlas,
    List<RSTransform> transforms,
    List<Rect> rects,
    List<Color>? colors,
    BlendMode? blendMode,
    Rect? cullRect,
    Paint paint,
  ) => paints.add(paint);
}
