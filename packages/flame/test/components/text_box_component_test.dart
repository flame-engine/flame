import 'dart:ui';

import 'package:canvas_test/canvas_test.dart';
import 'package:flame/components.dart';
import 'package:flame/palette.dart';
import 'package:flame/text.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TextBoxComponent', () {
    test('growing box with empty text', () {
      final c = TextBoxComponent(
        text: '',
        boxConfig: const TextBoxConfig(growingBox: true),
      );

      expect(c.size.x, 2 * 8);
      expect(c.size.y, 2 * 8);
    });

    testWithFlameGame('growing box text set to empty', (game) async {
      final c = TextBoxComponent(
        text: 'Hello',
        boxConfig: const TextBoxConfig(growingBox: true),
      );
      game.world.add(c);
      await game.ready();
      expect(c.size.x, greaterThan(2 * 8));

      c.text = '';
      game.update(0);
      expect(c.size.x, 2 * 8);
    });

    test('size is properly computed', () {
      final c = TextBoxComponent(
        text: 'The quick brown fox jumps over the lazy dog.',
        boxConfig: const TextBoxConfig(
          maxWidth: 100.0,
        ),
      );

      expect(c.size.x, 100 + 2 * 8);
      expect(c.size.y, greaterThan(1));
    });

    test('size is properly computed with new line character', () {
      final c = TextBoxComponent(
        text: 'The quick brown fox \n jumps over the lazy dog.',
        boxConfig: const TextBoxConfig(
          maxWidth: 100.0,
        ),
      );

      expect(c.size.x, 100 + 2 * 8);
      expect(c.lines.length, greaterThan(2));
      expect(c.size.y, greaterThan(50));
    });

    test('lines are properly computed with new line character', () {
      final c = TextBoxComponent(
        text: 'The quick brown fox \n jumps over the lazy dog.',
        boxConfig: const TextBoxConfig(
          maxWidth: 400.0,
        ),
      );

      // TextPainter preserves trailing spaces before line breaks
      expect(
        c.lines,
        ['The quick brown ', 'fox ', ' jumps over the ', 'lazy dog.'],
      );
    });

    test('Chinese text wraps correctly without spaces', () {
      const maxWidth = 100.0;
      final c = TextBoxComponent(
        text: '''编写这些测试的人明显是一个天才（而且非常谦虚）。他们值得终生免费咖啡。这些测试需要奥妙的智慧、无穷的耐心和可能太多的咖啡因。''',
        textRenderer: TextPaint(
          style: const TextStyle(fontSize: 16),
        ),
        boxConfig: const TextBoxConfig(
          maxWidth: maxWidth,
        ),
      );

      // With the fix, Chinese text should wrap across multiple lines
      // Without the fix, it would be a single long line
      expect(c.lines.length, greaterThan(1));

      // Each line should be shorter than maxWidth
      for (final line in c.lines) {
        final lineMetrics = c.textRenderer.getLineMetrics(line);
        expect(
          lineMetrics.width,
          lessThanOrEqualTo(maxWidth),
          reason: 'Line "$line" exceeds maxWidth',
        );
      }
    });

    test('Japanese text wraps correctly without spaces', () {
      const maxWidth = 100.0;
      final c = TextBoxComponent(
        text: '''これらのテストを書いた人は明らかに天才です（そしてとても謙虚です）。彼らは生涉無料コーヒーを受けるに値します。これらのテストは絶妙な知恵、無限の忍耐、そしておそらくカフェインの取りすぎが必要でした。''',
        textRenderer: TextPaint(
          style: const TextStyle(fontSize: 16),
        ),
        boxConfig: const TextBoxConfig(
          maxWidth: maxWidth,
        ),
      );

      // Japanese text should also wrap across multiple lines
      expect(c.lines.length, greaterThan(1));

      // Each line should be shorter than maxWidth
      for (final line in c.lines) {
        final lineMetrics = c.textRenderer.getLineMetrics(line);
        expect(
          lineMetrics.width,
          lessThanOrEqualTo(maxWidth),
          reason: 'Line "$line" exceeds maxWidth',
        );
      }
    });

    test('Korean text wraps correctly without spaces', () {
      const maxWidth = 100.0;
      final c = TextBoxComponent(
        text: '''이테스트를작성한사람은분명천재입니다（그리고매우겸손합니다）。그들은평생무료커피를받을자격이있습니다。이테스트들은놀라운지혜와무한한인내심그리고아마도너무많은카페인이필요했습니다。''',
        textRenderer: TextPaint(
          style: const TextStyle(fontSize: 16),
        ),
        boxConfig: const TextBoxConfig(
          maxWidth: maxWidth,
        ),
      );

      // Korean text should also wrap across multiple lines
      expect(c.lines.length, greaterThan(1));

      // Each line should be shorter than maxWidth
      for (final line in c.lines) {
        final lineMetrics = c.textRenderer.getLineMetrics(line);
        expect(
          lineMetrics.width,
          lessThanOrEqualTo(maxWidth),
          reason: 'Line "$line" exceeds maxWidth',
        );
      }
    });

    test('boxConfig gets set', () {
      const firstConfig = TextBoxConfig(maxWidth: 400, timePerChar: 0.1);
      const secondConfig = TextBoxConfig(maxWidth: 300, timePerChar: 0.2);
      final c = TextBoxComponent(
        text: 'The quick brown fox jumps over the lazy dog.',
        boxConfig: firstConfig,
      );
      expect(
        c.boxConfig,
        firstConfig,
      );
      c.boxConfig = secondConfig;
      expect(
        c.boxConfig,
        secondConfig,
      );
    });

    test('maxWidth causes text reflow', () async {
      const firstConfig = TextBoxConfig();
      const secondConfig = TextBoxConfig(maxWidth: 640);
      final c = TextBoxComponent(
        text: 'The quick brown fox jumps over the lazy dog.',
        boxConfig: firstConfig,
        textRenderer: TextPaint(
          style: const TextStyle(fontSize: 10),
        ),
      );
      c.boxConfig = secondConfig;
      expect(c.lines.length, 1);
    });

    group('maxLines', () {
      const text = 'The quick brown fox jumps over the lazy dog.';
      const width = 100.0;

      test('all lines are kept by default', () {
        final c = TextBoxComponent(
          text: text,
          boxConfig: const TextBoxConfig(maxWidth: width),
        );

        expect(c.boxConfig.maxLines, isNull);
        expect(c.lines.length, greaterThan(2));
      });

      test('cuts the text off after the last allowed line', () {
        final full = TextBoxComponent(
          text: text,
          boxConfig: const TextBoxConfig(maxWidth: width),
        );
        final limited = TextBoxComponent(
          text: text,
          boxConfig: const TextBoxConfig(maxWidth: width, maxLines: 2),
        );

        expect(limited.lines, full.lines.sublist(0, 2));
      });

      test('the height of the box only fits the remaining lines', () {
        final c = TextBoxComponent(
          text: text,
          boxConfig: const TextBoxConfig(maxWidth: width, maxLines: 2),
        );

        expect(c.size.y, 2 * c.lineHeight + 2 * 8);
      });

      test('does nothing when the text fits', () {
        final c = TextBoxComponent(
          text: 'foo',
          boxConfig: const TextBoxConfig(maxLines: 2),
        );

        expect(c.lines, ['foo']);
      });

      test('counts hard line breaks as lines', () {
        final c = TextBoxComponent(
          text: 'one\ntwo\nthree',
          boxConfig: const TextBoxConfig(maxLines: 2),
        );

        expect(c.lines, ['one', 'two']);
      });

      test('applies to renderers that split on spaces', () {
        final c = TextBoxComponent(
          text: text,
          textRenderer: _NonTextPaintRenderer(),
          boxConfig: const TextBoxConfig(maxWidth: width, maxLines: 2),
        );

        expect(c.lines.length, 2);
        expect(c.size.y, 2 * c.lineHeight + 2 * 8);
      });

      test('changing maxLines reflows the text', () {
        final c = TextBoxComponent(
          text: text,
          boxConfig: const TextBoxConfig(maxWidth: width),
        );
        final fullLines = List.of(c.lines);

        c.boxConfig = c.boxConfig.copyWith(maxLines: 1);
        expect(c.lines, fullLines.sublist(0, 1));

        c.boxConfig = const TextBoxConfig(maxWidth: width);
        expect(c.lines, fullLines);
      });

      test('changing the text respects maxLines', () {
        final c = TextBoxComponent(
          text: 'foo',
          boxConfig: const TextBoxConfig(maxWidth: width, maxLines: 2),
        );

        c.text = text;
        expect(c.lines.length, 2);
      });

      test('copyWith keeps maxLines', () {
        const config = TextBoxConfig(maxLines: 3);

        expect(config.copyWith(maxWidth: 10).maxLines, 3);
        expect(config.copyWith(maxLines: 4).maxLines, 4);
      });

      test('must be greater than zero', () {
        expect(() => TextBoxConfig(maxLines: 0), throwsAssertionError);
      });

      testWithFlameGame(
        'the typing effect finishes with the last remaining character',
        (game) async {
          var completed = 0;
          final c = TextBoxComponent(
            text: text,
            boxConfig: const TextBoxConfig(
              maxWidth: width,
              maxLines: 1,
              timePerChar: 1.0,
            ),
            onComplete: () => completed++,
          );
          await game.ensureAdd(c);
          final visibleLength = c.lines.single.length;
          expect(visibleLength, lessThan(text.length));

          game.update(visibleLength - 1);
          expect(c.finished, isFalse);
          expect(completed, 0);

          game.update(1);
          expect(c.finished, isTrue);
          expect(completed, 1);
        },
      );
    });

    test('skip method sets boxConfig timePerChar to 0', () {
      const firstConfig = TextBoxConfig(maxWidth: 400, timePerChar: 0.1);
      final c = TextBoxComponent(
        text: 'The quick brown fox jumps over the lazy dog.',
        boxConfig: firstConfig,
      );
      expect(
        c.boxConfig,
        firstConfig,
      );
      c.skip();
      expect(c.boxConfig.timePerChar, 0);
      // other props are preserved
      expect(c.boxConfig.maxWidth, 400);
    });

    testWithFlameGame(
      'setting dismissDelay removes component when finished',
      (game) async {
        final component = TextBoxComponent(
          text: 'foo bar',
          boxConfig: const TextBoxConfig(
            dismissDelay: 10.0,
            timePerChar: 1.0,
          ),
        );

        await game.ensureAdd(component);
        game.update(8);
        expect(component.isMounted, isTrue);
        game.update(9);
        expect(component.finished, isTrue);
        expect(component.isRemoving, isTrue);
        game.update(0);
        expect(component.isMounted, isFalse);
      },
    );

    testWithFlameGame('onLoad waits for cache to be done', (game) async {
      final c = TextBoxComponent(text: 'foo bar');

      await game.ensureAdd(c);

      final canvas = MockCanvas();
      game.render(canvas); // this should render the cache
      expect(
        canvas,
        MockCanvas(mode: AssertionMode.containsAnyOrder)..drawImage(
          null,
          Offset.zero,
          BasicPalette.white.paint(),
        ),
      );
    });

    testWithFlameGame('draws the cached image with the component paint', (
      game,
    ) async {
      final c = TextBoxComponent(text: 'foo bar');
      await game.ensureAdd(c);

      c.setOpacity(0.5);

      final canvas = MockCanvas();
      game.render(canvas);
      expect(
        canvas,
        MockCanvas(mode: AssertionMode.containsAnyOrder)..drawImage(
          null,
          Offset.zero,
          Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.5),
        ),
      );
    });

    testWithFlameGame('setColor redraws the text with the color', (
      game,
    ) async {
      final c = TextBoxComponent<TextPaint>(text: 'foo bar');
      await game.ensureAdd(c);
      final image = c.cache;

      c.setColor(const Color(0xFFFF0000));
      game.update(0);
      await Future<void>.delayed(Duration.zero);

      final renderer = c.coloredTextRenderer as TextPaint;
      expect(renderer.style.color, const Color(0xFFFF0000));
      expect(c.cache, isNot(same(image)));
    });

    testWithFlameGame(
      'internal image is disposed when component is removed',
      (game) async {
        final c = TextBoxComponent(text: 'foo bar');

        await game.ensureAdd(c);
        final imageCache = c.cache;

        final canvas = MockCanvas();
        game.render(canvas);
        game.remove(c);
        game.update(0);
        expect(imageCache, isNotNull);
        expect(imageCache!.debugDisposed, isTrue);
        expect(c.cache, null);
      },
    );

    testWithFlameGame(
      'does not throw if the cached image was already disposed '
      '(regression #3724)',
      (game) async {
        final c = TextBoxComponent(text: 'foo bar');

        await game.ensureAdd(c);
        final imageCache = c.cache;
        expect(imageCache, isNotNull);

        // Simulate the native peer being collected before our delayed
        // dispose / onRemove runs by disposing the cached image first.
        imageCache!.dispose();
        expect(imageCache.debugDisposed, isTrue);

        // Removing the component must not crash even though dispose() on the
        // already-disposed image would normally throw a StateError.
        expect(() {
          game.remove(c);
          game.update(0);
        }, returnsNormally);
        expect(c.cache, null);
      },
    );

    testWithFlameGame(
      'internal image is redrawn when component is re-added',
      (game) async {
        final c = TextBoxComponent(text: 'foo bar');

        await game.ensureAdd(c);
        game.remove(c);
        game.update(0);
        await game.ensureAdd(c);
        expect(c.isMounted, true);

        await null;
        expect(c.cache, isNotNull);
        expect(c.cache!.debugDisposed, isFalse);
      },
    );

    testWithFlameGame(
      'TextBoxComponent notifies if a new line is added and requires space',
      (game) async {
        var lineSize = 0.0;
        final textBoxComponent = TextBoxComponent(
          size: Vector2(50, 50),
          text: '''This 
test
has
five
lines.''',
        );
        expect(textBoxComponent.newLinePositionNotifier.value, equals(0));

        textBoxComponent.newLinePositionNotifier.addListener(() {
          lineSize += textBoxComponent.newLinePositionNotifier.value;
        });
        await game.ensureAdd(textBoxComponent);
        expect(lineSize, greaterThan(0));
      },
    );

    testWithFlameGame('TextBoxComponent skips to the end of text', (
      game,
    ) async {
      final textBoxComponent1 = TextBoxComponent(
        text: 'aaa',
        boxConfig: const TextBoxConfig(timePerChar: 1.0),
      );
      await game.ensureAdd(textBoxComponent1);
      // forward time by 2.5 seconds
      game.update(2.5);
      expect(textBoxComponent1.finished, false);
      // flush
      game.update(0.6);
      expect(textBoxComponent1.finished, true);

      // reset
      await game.ensureRemove(textBoxComponent1);

      final textBoxComponent2 = TextBoxComponent(
        text: 'aaa',
        boxConfig: const TextBoxConfig(timePerChar: 1.0),
      );
      await game.ensureAdd(textBoxComponent2);
      expect(textBoxComponent2.finished, false);
      // Simulate running 0.5 seconds before skipping
      game.update(0.5);
      textBoxComponent2.skip();
      expect(textBoxComponent2.finished, true);
    });

    testWithFlameGame('disposes the images of overlapping redraws', (
      game,
    ) async {
      final component = _CacheRecordingTextBoxComponent(text: 'foo');
      await game.ensureAdd(component);

      await Future.wait([component.redraw(), component.redraw()]);
      await Future<void>.delayed(const Duration(milliseconds: 200));

      final images = component.assignedImages;
      expect(images.length, greaterThan(2));
      for (final image in images.take(images.length - 1)) {
        expect(image.debugDisposed, isTrue);
      }
      expect(images.last.debugDisposed, isFalse);
    });

    testWithFlameGame(
      'TextBoxComponent resets animation to the start of text',
      (
        game,
      ) async {
        final textBoxComponent1 = TextBoxComponent(
          text: 'aaa',
          boxConfig: const TextBoxConfig(timePerChar: 1.0),
        );
        await game.ensureAdd(textBoxComponent1);
        // forward time by 2.5 seconds
        game.update(2.5);
        expect(textBoxComponent1.finished, false);
        // flush
        game.update(0.6);
        expect(textBoxComponent1.finished, true);
        // reset animation
        textBoxComponent1.resetAnimation();
        // 'finished' state should reset immediately
        expect(textBoxComponent1.finished, false);
        expect(textBoxComponent1.currentChar, 0);
        expect(textBoxComponent1.currentLine, 0);
        game.update(2.5);
        expect(textBoxComponent1.finished, false);
        game.update(0.6);
        expect(textBoxComponent1.finished, true);
      },
    );

    testGolden(
      'Alignment options',
      (game, tester) async {
        game.addAll([
          _FramedTextBox(
            text: 'I strike quickly, being moved.',
            position: Vector2(10.5, 10),
            size: Vector2(390, 100),
            align: Anchor.topLeft,
          ),
          _FramedTextBox(
            text: 'But thou art not quickly moved to strike.',
            position: Vector2(10, 120),
            size: Vector2(390, 115),
            align: Anchor.topCenter,
          ),
          _FramedTextBox(
            text: 'A dog of the house of Montague moves me.',
            position: Vector2(10, 245),
            size: Vector2(390, 115),
            align: Anchor.topRight,
          ),
          _FramedTextBox(
            // cSpell:ignore runn'st (old english)
            text:
                'To move is to stir, and to be valiant is to stand. '
                "Therefore, if thou art moved, thou runn'st away.",
            position: Vector2(10, 370),
            size: Vector2(390, 220),
            align: Anchor.bottomRight,
          ),
          _FramedTextBox(
            text:
                'A dog of that house shall move me to stand. I will take '
                'the wall of any man or maid of Montague‘s.',
            position: Vector2(410, 10),
            size: Vector2(380, 300),
            align: Anchor.center,
          ),
          _FramedTextBox(
            text:
                'That shows thee a weak slave; for the weakest goes to the '
                'wall.',
            position: Vector2(410, 320) + Vector2(380, 270),
            size: Vector2(380, 270),
            align: Anchor.centerRight,
            anchor: Anchor.bottomRight,
          ),
        ]);
      },
      goldenFile: '_goldens/text_box_component_test_1.png',
    );
  });

  testGolden(
    'Big upscale',
    (game, tester) async {
      game.addAll([
        TextBoxComponent(
          text: 'quickly',
          pixelRatio: 8,
        ),
      ]);
    },
    size: Vector2(512, 64),
    goldenFile: '_goldens/text_box_component_test_2.png',
  );
}

class _FramedTextBox({
  required String super.text,
  super.align,
  super.position,
  super.size,
  super.anchor,
}) extends TextBoxComponent {
  this
    : super(
        textRenderer: DebugTextRenderer(fontSize: 22),
      );

  final Paint _borderPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..color = const Color(0xff00ff00);

  @override
  void render(Canvas canvas) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(size.toRect(), const Radius.circular(5)),
      _borderPaint,
    );
    super.render(canvas);
  }
}

class _NonTextPaintRenderer() extends TextRenderer {
  final TextPaint _textPaint = TextPaint();

  @override
  InlineTextElement format(String text) => _textPaint.format(text);

  @override
  TextRenderer copyWithPaint(Paint paint) => this;
}

class _CacheRecordingTextBoxComponent({super.text}) extends TextBoxComponent {
  final assignedImages = <Image>[];
  Image? _cache;

  @override
  Image? get cache => _cache;

  @override
  set cache(Image? value) {
    if (value != null) {
      assignedImages.add(value);
    }
    _cache = value;
  }
}
