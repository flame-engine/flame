import 'dart:ui';

import 'package:flame/extensions.dart';
import 'package:flame/src/anchor.dart';
import 'package:flame/text.dart';

/// [TextRenderer] is an abstract interface for a class that can convert an
/// arbitrary string of text into a renderable [InlineTextElement].
abstract class TextRenderer() {
  InlineTextElement format(String text);

  LineMetrics getLineMetrics(String text) {
    return format(text).metrics;
  }

  /// Returns a copy of this renderer with [paint] applied on top of its own
  /// styling.
  ///
  /// This is used by `TextComponent` whenever its paint changes, for example
  /// by an `OpacityEffect` or a `ColorEffect`. The returned renderer should
  /// keep the colors and other properties of this renderer, and scale its
  /// opacity by the opacity of [paint]. Implementations are always given the
  /// renderer that was originally set on the component, or its
  /// [copyWithColor] copy, never a previously returned copy, so the opacity
  /// does not compound.
  TextRenderer copyWithPaint(Paint paint);

  /// Returns a copy of this renderer that draws its text in [color].
  ///
  /// This is used by `TextComponent` when its color is set through
  /// `setColor`, before [copyWithPaint] applies the opacity of the component.
  /// The other properties of this renderer, such as its shadows, should be
  /// kept.
  ///
  /// The default implementation returns this renderer unchanged, so renderers
  /// that do not override it ignore the color.
  // ignore: avoid_returning_this
  TextRenderer copyWithColor(Color color) => this;

  void render(
    Canvas canvas,
    String text,
    Vector2 position, {
    Anchor anchor = Anchor.topLeft,
  }) {
    format(text).render(canvas, position, anchor: anchor);
  }
}
