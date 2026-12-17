import 'package:flame/cache.dart';
import 'package:flame/text.dart';
import 'package:flutter/rendering.dart';

/// [TextPaint] applies a Flutter [TextStyle] to a string of
/// text, creating a [TextPainterTextElement].
class TextPaint({
  TextStyle? style,
  final TextDirection textDirection = TextDirection.ltr,
}) extends TextRenderer {
  final TextStyle style = style ?? defaultTextStyle;
  @override
  TextPainterTextElement format(String text) {
    final tp = toTextPainter(text);
    return TextPainterTextElement(tp);
  }

  final MemoryCache<String, TextPainter> _textPainterCache = MemoryCache();

  static const TextStyle defaultTextStyle = TextStyle(
    color: Color(0xFFFFFFFF),
    fontFamily: 'Arial',
    fontSize: 24,
  );

  /// Returns a [TextPainter] that allows for text rendering and size
  /// measuring.
  ///
  /// A [TextPainter] has three important properties: paint, width and
  /// height (or size).
  ///
  /// Example usage:
  ///
  ///   const config = TextPaint(fontSize: 48.0, fontFamily: 'Arial');
  ///   final tp = config.toTextPainter('Score: $score');
  ///   tp.paint(canvas, const Offset(10, 10));
  ///
  /// However, you probably want to use the [render] method which already
  /// takes the anchor into consideration.
  /// That way, you don't need to perform the math for that yourself.
  TextPainter toTextPainter(String text) {
    if (!_textPainterCache.containsKey(text)) {
      final tp = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: textDirection,
      );
      tp.layout();
      _textPainterCache.setValue(text, tp);
    }
    return _textPainterCache.getValue(text)!;
  }

  /// Returns a copy of this [TextPaint] where [paint] is applied on top of
  /// the [style].
  ///
  /// The opacity of [paint] scales the opacity of the text color, the
  /// [TextStyle.shadows], the decoration color and the background, so opacity
  /// changes made to the paint of a component affect the whole text without
  /// discarding the colors that the [style] defines. The color filter, mask
  /// filter and shader of [paint] are applied to the glyphs when set.
  @override
  TextRenderer copyWithPaint(Paint paint) {
    final opacity = paint.color.a;
    return copyWith(
      (style) {
        return style.copyWith(
          foreground: _foregroundWithPaint(style, paint),
          shadows: style.shadows
              ?.map((shadow) => _shadowWithOpacity(shadow, opacity))
              .toList(),
          decorationColor: _withOpacity(style.decorationColor, opacity),
          backgroundColor: _withOpacity(style.backgroundColor, opacity),
          background: _paintWithOpacity(style.background, opacity),
        );
      },
    );
  }

  /// Returns a copy of this [TextPaint] where the text color of the [style]
  /// is [color].
  ///
  /// When the [style] has a [TextStyle.foreground] paint, for example for
  /// stroked text, the color of that paint is replaced and its other
  /// properties are kept.
  @override
  TextRenderer copyWithColor(Color color) {
    return copyWith((style) {
      final foreground = style.foreground;
      return foreground == null
          ? style.copyWith(color: color)
          : style.copyWith(foreground: Paint.from(foreground)..color = color);
    });
  }

  static Paint _foregroundWithPaint(TextStyle style, Paint paint) {
    final foreground = style.foreground;
    final color = foreground?.color ?? style.color ?? defaultTextStyle.color!;
    return (foreground == null ? Paint() : Paint.from(foreground))
      ..color = color.withValues(alpha: color.a * paint.color.a)
      ..colorFilter = paint.colorFilter ?? foreground?.colorFilter
      ..maskFilter = paint.maskFilter ?? foreground?.maskFilter
      ..shader = paint.shader ?? foreground?.shader;
  }

  static Shadow _shadowWithOpacity(Shadow shadow, double opacity) {
    return Shadow(
      color: shadow.color.withValues(alpha: shadow.color.a * opacity),
      offset: shadow.offset,
      blurRadius: shadow.blurRadius,
    );
  }

  static Color? _withOpacity(Color? color, double opacity) {
    return color?.withValues(alpha: color.a * opacity);
  }

  static Paint? _paintWithOpacity(Paint? paint, double opacity) {
    if (paint == null) {
      return null;
    }
    return Paint.from(paint)
      ..color = paint.color.withValues(alpha: paint.color.a * opacity);
  }

  TextPaint copyWith(
    TextStyle Function(TextStyle) transform, {
    TextDirection? textDirection,
  }) {
    return TextPaint(
      style: transform(style),
      textDirection: textDirection ?? this.textDirection,
    );
  }

  InlineTextStyle asInlineTextStyle() {
    return InlineTextStyle(
      color: style.color,
      fontFamily: style.fontFamily,
      fontSize: style.fontSize,
      fontWeight: style.fontWeight,
      fontStyle: style.fontStyle,
      letterSpacing: style.letterSpacing,
      wordSpacing: style.wordSpacing,
      height: style.height,
      leadingDistribution: style.leadingDistribution,
      shadows: style.shadows,
      fontFeatures: style.fontFeatures,
      fontVariations: style.fontVariations,
      decoration: style.decoration,
      decorationColor: style.decorationColor,
      decorationStyle: style.decorationStyle,
      decorationThickness: style.decorationThickness,
      background: _extractBackground(style),
      foreground: style.foreground,
    );
  }

  Paint? _extractBackground(TextStyle style) {
    if (style.background != null) {
      return style.background;
    }
    if (style.backgroundColor != null) {
      return Paint()..color = style.backgroundColor!;
    }
    return null;
  }
}
