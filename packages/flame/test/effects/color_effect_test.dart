import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/palette.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

class _PaintComponent() extends Component with HasPaint;

void main() {
  group('ColorEffect', () {
    testWithFlameGame('applies the correct color filter', (game) async {
      final component = _PaintComponent();
      await game.ensureAdd(component);
      // has distinct components, so a swap fails
      final color = BasicPalette.pink.color;
      component.add(
        ColorEffect(color, EffectController(duration: 1)),
      );
      game.update(0);
      expect(
        component.paint.colorFilter.toString(),
        equals(
          'ColorFilter.mode(Color(alpha: 0.0000, red: 1.0000, green: '
          '0.4118, blue: 0.7059, colorSpace: ColorSpace.sRGB),'
          ' BlendMode.srcATop)',
        ),
      );

      game.update(0.5);
      expect(
        component.paint.colorFilter.toString(),
        equals(
          'ColorFilter.mode(Color(alpha: 0.5000, red: 1.0000, green: '
          '0.4118, blue: 0.7059, colorSpace: ColorSpace.sRGB), '
          'BlendMode.srcATop)',
        ),
      );
    });

    testWithFlameGame(
      'resets the color filter to the original state',
      (game) async {
        final component = _PaintComponent();
        await game.ensureAdd(component);

        final originalColorFilter = component.paint.colorFilter;
        final color = BasicPalette.red.color;

        final effect = ColorEffect(
          color,
          EffectController(duration: 1),
        );
        component.add(effect);
        game.update(0.5);

        expect(
          originalColorFilter,
          isNot(equals(component.paint.colorFilter)),
        );

        effect.reset();

        expect(
          originalColorFilter,
          equals(component.paint.colorFilter),
        );
      },
    );

    testWithFlameGame(
      'resets the color filter to the original state',
      (game) async {
        final component = _PaintComponent();
        await game.ensureAdd(component);

        final originalColorFilter = component.paint.colorFilter;
        final color = BasicPalette.red.color;

        final effect = ColorEffect(
          color,
          EffectController(duration: 1),
        );
        component.add(effect);
        game.update(0.5);

        expect(
          originalColorFilter,
          isNot(equals(component.paint.colorFilter)),
        );

        effect.reset();

        expect(
          originalColorFilter,
          equals(component.paint.colorFilter),
        );
      },
    );

    testWithFlameGame(
      'reset notifies the component of the restored color filter',
      (game) async {
        final component = TextComponent<TextPaint>(text: 'foo');
        await game.ensureAdd(component);

        final effect = ColorEffect(
          BasicPalette.red.color,
          EffectController(duration: 1),
        );
        await component.ensureAdd(effect);
        game.update(0.5);
        expect(
          component.paintedTextRenderer.style.foreground!.colorFilter,
          isNotNull,
        );

        effect.reset();

        expect(
          component.paintedTextRenderer.style.foreground!.colorFilter,
          isNull,
        );
      },
    );

    testWithFlameGame(
      'can be re-added in the component tree',
      (game) async {
        final component = _PaintComponent();
        await game.ensureAdd(component);

        final effect = ColorEffect(
          BasicPalette.red.color,
          EffectController(duration: 1),
        );
        await component.ensureAdd(effect);
        game.update(0.5);
        effect.removeFromParent();
        game.update(0.0);
        component.add(effect);
        expect(
          () => game.update(0),
          returnsNormally,
        );
      },
    );

    testWithFlameGame(
      'will clamp controllers that over or under set the progress value',
      (game) async {
        final component = _PaintComponent();
        await game.ensureAdd(component);

        final effect = ColorEffect(
          opacityFrom: 1,
          opacityTo: 0,
          BasicPalette.black.color,
          ZigzagEffectController(
            period: 1,
          ),
        );
        await component.ensureAdd(effect);
        expect(
          () => game.update(0.56),
          returnsNormally,
        );
      },
    );

    test('Validates opacity values', () {
      expect(
        () => ColorEffect(
          BasicPalette.blue.color,
          EffectController(duration: 1),
          opacityTo: 1.1,
        ),
        throwsAssertionError,
      );

      expect(
        () => ColorEffect(
          BasicPalette.blue.color,
          EffectController(duration: 1),
          opacityFrom: 255,
        ),
        throwsAssertionError,
      );

      expect(
        () => ColorEffect(
          BasicPalette.blue.color,
          EffectController(duration: 1),
          opacityTo: -254,
        ),
        throwsAssertionError,
      );

      expect(
        () => ColorEffect(
          BasicPalette.blue.color,
          EffectController(duration: 1),
          opacityFrom: -0.5,
        ),
        throwsAssertionError,
      );

      expect(
        () => ColorEffect(
          BasicPalette.blue.color,
          EffectController(duration: 1),
          opacityFrom: 0.1,
          opacityTo: 0.9,
        ),
        returnsNormally,
      );
    });
  });
}
