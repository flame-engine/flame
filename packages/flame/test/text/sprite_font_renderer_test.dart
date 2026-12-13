import 'dart:ui';

import 'package:canvas_test/canvas_test.dart';
import 'package:flame/components.dart';
import 'package:flame/text.dart';
import 'package:flame_test/flame_test.dart';
import 'package:test/test.dart';

import '../_resources/load_image.dart';

void main() {
  group('SpriteFontRenderer', () {
    test('creating SpriteFontRenderer', () async {
      final renderer = await _createRenderer();
      expect(renderer.font.source, isA<Image>());
      expect(renderer.font.size, 6);
      expect(renderer.scale, 1.0);
      expect(renderer.letterSpacing, 0);

      expect(
        () => renderer.render(MockCanvas(), 'Ї', Vector2.zero()),
        throwsA(
          isArgumentError.having(
            (e) => e.message,
            'message',
            'No glyph data for character "Ї"',
          ),
        ),
      );
    });

    test('copyWithPaint keeps the renderer properties', () async {
      final renderer = await _createRenderer(scale: 2, letterSpacing: 1);
      const colorFilter = ColorFilter.mode(Color(0xFFFF0000), BlendMode.srcIn);
      renderer.paint.colorFilter = colorFilter;

      final copy = renderer.copyWithPaint(
        Paint()..color = const Color(0x80FFFFFF),
      ) as SpriteFontRenderer;

      expect(copy.font, same(renderer.font));
      expect(copy.scale, 2);
      expect(copy.letterSpacing, 1);
      expect(copy.paint, isNot(same(renderer.paint)));
      expect(copy.paint.colorFilter, colorFilter);
      expectColorAlpha(copy.paint.color, const Color(0x80FFFFFF));
    });

    test(
      'copyWithColor colors the glyphs and keeps the renderer properties',
      () async {
        final renderer = await _createRenderer(scale: 2, letterSpacing: 1);

        final copy = renderer.copyWithColor(
          const Color(0xFFFF0000),
        ) as SpriteFontRenderer;

        expect(copy.font, same(renderer.font));
        expect(copy.scale, 2);
        expect(copy.letterSpacing, 1);
        expect(
          copy.paint.colorFilter,
          const ColorFilter.mode(Color(0xFFFF0000), BlendMode.srcIn),
        );
        expect(renderer.paint.colorFilter, isNull);
      },
    );

    testGolden(
      'text rendering at different scales',
      (game, tester) async {
        game.addAll([
          RectangleComponent(size: Vector2(800, 600)),
          TextBoxComponent(
            text: _textSample,
            textRenderer: await _createRenderer(letterSpacing: 1),
            boxConfig: const TextBoxConfig(maxWidth: 800),
          ),
          TextBoxComponent(
            text: _textSample,
            textRenderer: await _createRenderer(scale: 2),
            boxConfig: const TextBoxConfig(maxWidth: 800),
            position: Vector2(0, 100),
          ),
          TextComponent(
            text: 'FLAME',
            textRenderer: (await _createRenderer(scale: 25))
              ..paint.color = const Color(0x44000000),
            position: Vector2(400, 500),
            anchor: Anchor.center,
          ),
        ]);
      },
      goldenFile: '_goldens/sprite_font_renderer_1.png',
    );

    testGolden(
      'Render text with ligatures',
      (game, tester) async {
        final font = SpriteFont(
          source: await loadImage('sprite_font.png'),
          size: 18,
          ascent: 14,
          glyphs: [
            Glyph('a', left: 5, top: 1, width: 10),
            Glyph('b', left: 26, top: 1, width: 9),
            Glyph('c', left: 46, top: 1, width: 9),
            Glyph('d', left: 66, top: 1, width: 9),
            Glyph('e', left: 86, top: 1, width: 9),
            Glyph('f', left: 51, top: 21, width: 6),
            Glyph('ff', left: 66, top: 21, width: 10),
            Glyph('g', left: 86, top: 21, width: 9),
            Glyph('Flame', left: 3, top: 21, width: 41),
            Glyph(
              ' ',
              left: 0,
              top: 0,
              width: 9,
              srcTop: 0,
              srcBottom: 0,
              srcLeft: 0,
              srcRight: 0,
            ),
          ],
        );
        // cSpell:ignore caffefe, badface
        game.addAll([
          RectangleComponent(
            size: Vector2(200, 200),
            paint: Paint()..color = const Color(0xffd1dae1),
          ),
          TextComponent(
            text: 'facade',
            textRenderer: SpriteFontRenderer.fromFont(font),
            position: Vector2(10, 10),
          ),
          TextComponent(
            text: 'caffefe',
            textRenderer: SpriteFontRenderer.fromFont(font, scale: 2),
            position: Vector2(10, 30),
          ),
          TextComponent(
            text: 'Flame bag',
            textRenderer: SpriteFontRenderer.fromFont(font, scale: 2),
            position: Vector2(10, 70),
          ),
          TextComponent(
            text: 'faded cabbage gaffe',
            textRenderer: SpriteFontRenderer.fromFont(font, letterSpacing: 1),
            position: Vector2(10, 110),
          ),
        ]);
      },
      goldenFile: '_goldens/sprite_font_renderer_2.png',
      size: Vector2(200, 140),
    );

    testGolden(
      'Render text with large src rectangles',
      (game, tester) async {
        final font = SpriteFont(
          source: await loadImage('sprite_font.png'),
          size: 18,
          ascent: 14,
          glyphs: [
            Glyph(
              'a',
              left: 5,
              top: 1,
              width: 10,
              srcLeft: 0,
              srcTop: 0,
              srcRight: 20,
              srcBottom: 20,
            ),
            Glyph(
              'b',
              left: 26,
              top: 1,
              width: 9,
              srcLeft: 20,
              srcTop: 0,
              srcBottom: 20,
              srcRight: 40,
            ),
            Glyph(
              'c',
              left: 46,
              top: 1,
              width: 9,
              srcLeft: 40,
              srcTop: 0,
              srcBottom: 20,
              srcRight: 60,
            ),
            Glyph(
              'd',
              left: 66,
              top: 1,
              width: 9,
              srcLeft: 60,
              srcTop: 0,
              srcBottom: 20,
              srcRight: 80,
            ),
            Glyph(
              'e',
              left: 86,
              top: 1,
              width: 9,
              srcLeft: 80,
              srcTop: 0,
              srcBottom: 20,
              srcRight: 100,
            ),
            Glyph(
              'f',
              left: 51,
              top: 21,
              width: 6,
              srcLeft: 46,
              srcTop: 20,
              srcBottom: 40,
              srcRight: 61,
            ),
            Glyph(
              'g',
              left: 86,
              top: 21,
              width: 9,
              srcLeft: 80,
              srcTop: 20,
              srcBottom: 40,
              srcRight: 100,
            ),
          ],
        );
        game.addAll([
          RectangleComponent(
            size: Vector2(200, 200),
            paint: Paint()..color = const Color(0xffd8e1c4),
          ),
          TextComponent(
            text: 'badface',
            textRenderer: SpriteFontRenderer.fromFont(font),
            position: Vector2(10, 10),
          ),
          TextComponent(
            text: 'badface',
            textRenderer: SpriteFontRenderer.fromFont(font, letterSpacing: 11),
            position: Vector2(10, 40),
          ),
        ]);
      },
      goldenFile: '_goldens/sprite_font_renderer_3.png',
      size: Vector2(200, 70),
    );

    testGolden(
      'Render colored text',
      (game, tester) async {
        const lines = [
          'ABCDEFGHIJKLMNOPQRSTUVWXYZ',
          'abcdefghijklmnopqrstuvwxyz',
        ];
        final font = SpriteFont(
          source: await loadImage('alphabet.png'),
          size: 6,
          ascent: 6,
          glyphs: [
            for (var j = 0; j < lines.length; j++)
              for (var i = 0; i < lines[j].length; i++)
                Glyph(lines[j][i], left: i * 6, top: 1 + j * 6),
          ],
        );
        const colors = [
          Color(0xffff0000),
          Color(0x66ff0000),
          Color(0x33ff0000),
          Color(0x11ff0000),
          Color(0xffffffff),
          Color(0xff8c27c9),
        ];
        game.addAll([
          RectangleComponent(
            size: Vector2(200, 200),
            paint: Paint()..color = const Color(0xffcfc6e5),
          ),
          for (var i = 0; i < colors.length; i++)
            TextComponent(
              text: 'pandemonium',
              textRenderer: SpriteFontRenderer.fromFont(
                font,
                scale: 2,
                color: colors[i],
              ),
              position: Vector2(10, 10 + i * 20),
            ),
        ]);
      },
      goldenFile: '_goldens/sprite_font_renderer_4.png',
      size: Vector2(200, 130),
    );
  });
}

const _textSample =
    'We hold these truths to be self-evident, that all men are '
    'created equal, that they are endowed by their Creator with certain '
    'unalienable Rights, that among these are Life, Liberty and the pursuit of '
    'Happiness. — That to secure these rights, Governments are instituted '
    'among Men, deriving their just powers from the consent of the governed, '
    '— That whenever any Form of Government becomes destructive of these ends, '
    'it is the Right of the People to alter or to abolish it, and to institute '
    'new Government, laying its foundation on such principles and organizing '
    'its powers in such form, as to them shall seem most likely to effect '
    'their Safety and Happiness. Prudence, indeed, will dictate that '
    'Governments long established should not be changed for light and '
    'transient causes; and accordingly all experience hath shewn, that mankind '
    'are more disposed to suffer, while evils are sufferable, than to right '
    'themselves by abolishing the forms to which they are accustomed. But when '
    'a long train of abuses and usurpations, pursuing invariably the same '
    'Object evinces a design to reduce them under absolute Despotism, it is '
    'their right, it is their duty, to throw off such Government, and to '
    'provide new Guards for their future security.';

Future<SpriteFontRenderer> _createRenderer({
  double scale = 1,
  double letterSpacing = 0,
}) async {
  const lines = [
    'ABCDEFGHIJKLMNOPQRSTUVWXYZ',
    'abcdefghijklmnopqrstuvwxyz',
    r'0123456789.,:;—_!?@$%+-=/*',
    '#^&()[]{}<>|\\\'"`~←→↑↓ ',
  ];
  return SpriteFontRenderer.fromFont(
    SpriteFont(
      source: await loadImage('alphabet.png'),
      size: 6,
      ascent: 6,
      glyphs: [
        for (var j = 0; j < lines.length; j++)
          for (var i = 0; i < lines[j].length; i++)
            Glyph(lines[j][i], left: i * 6, top: 1 + j * 6),
      ],
    ),
    scale: scale,
    letterSpacing: letterSpacing,
  );
}
