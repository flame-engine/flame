import 'dart:ui';

import 'package:flame/text.dart';

/// Text formatter suitable for use in golden tests. This formatter renders
/// words as rectangles.
///
/// Rendering regular text in golden tests is unreliable due to differences in
/// font definitions across platforms and different algorithms used for anti-
/// aliasing.
class DebugTextRenderer({
  final Color color = const Color(0xFFFFFFFF),
  final double fontSize = 16.0,
  final double lineHeight = 1.2,
  final FontWeight fontWeight = FontWeight.normal,
  final FontStyle fontStyle = FontStyle.normal,
}) extends TextRenderer {
  @override
  InlineTextElement format(String text) => _DebugTextElement(this, text);

  @override
  TextRenderer copyWithColor(Color color) {
    return DebugTextRenderer(
      color: color,
      fontSize: fontSize,
      lineHeight: lineHeight,
      fontWeight: fontWeight,
      fontStyle: fontStyle,
    );
  }

  @override
  TextRenderer copyWithPaint(Paint paint) {
    return DebugTextRenderer(
      color: color.withValues(alpha: color.a * paint.color.a),
      fontSize: fontSize,
      lineHeight: lineHeight,
      fontWeight: fontWeight,
      fontStyle: fontStyle,
    );
  }
}

class _DebugTextElement(final DebugTextRenderer style, final String text)
    extends InlineTextElement {
  this {
    final charWidth = style.fontSize * 1.0;
    final charHeight = style.fontSize;
    paint
      ..color = style.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * (style.fontWeight.value / 100) / 4;
    metrics = LineMetrics(
      width: text.length * charWidth,
      ascent: charHeight * (style.lineHeight + 1) / 2,
      descent: charHeight * (style.lineHeight - 1) / 2,
      baseline: charHeight * (style.lineHeight + 1) / 2,
    );
    assert(metrics.left == 0 && metrics.top == 0);
    _initRects(charWidth, charHeight);
  }

  final List<Rect> rects = [];
  final Paint paint = Paint();
  @override
  late final LineMetrics metrics;

  @override
  void draw(Canvas canvas) {
    canvas.save();
    if (style.fontStyle == FontStyle.italic) {
      canvas.skew(-0.25, 0);
      canvas.translate(metrics.bottom * 0.25, 0);
    }
    for (final rect in rects) {
      canvas.drawRect(rect, paint);
    }
    canvas.restore();
  }

  @override
  void translate(double dx, double dy) {
    metrics.translate(dx, dy);
    for (var i = 0; i < rects.length; i++) {
      rects[i] = rects[i].translate(dx, dy);
    }
  }

  void _initRects(double charWidth, double charHeight) {
    var i0 = 0;
    while (true) {
      while (i0 < text.length && text[i0] == ' ') {
        i0 += 1;
      }
      if (i0 == text.length) {
        break;
      }
      var i1 = i0;
      while (i1 < text.length && text[i1] != ' ') {
        i1 += 1;
      }
      rects.add(
        Rect.fromLTRB(
          i0 * charWidth,
          0,
          i1 * charWidth,
          charHeight,
        ).deflate(paint.strokeWidth / 2),
      );
      i0 = i1;
    }
  }
}
