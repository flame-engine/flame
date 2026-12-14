import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/text.dart';
import 'package:flutter/painting.dart';
import 'package:meta/meta.dart';

class TextComponent<T extends TextRenderer>({
  String? text,
  T? textRenderer,
  super.position,
  super.size,
  super.scale,
  super.angle,
  super.anchor,
  super.children,
  super.priority,
  super.key,
}) extends PositionComponent with HasPaint {
  this {
    _updateColoredTextRenderer();
    _updatePaintedTextRenderer();
    updateBounds();
  }

  String get text => _text;
  String _text = text ?? '';
  set text(String text) {
    if (_text != text) {
      _text = text;
      updateBounds();
    }
  }

  /// The renderer that was set on the component.
  ///
  /// The text is drawn with [paintedTextRenderer], which is derived from this
  /// renderer whenever the color or the [paint] changes, so this renderer is
  /// never modified by color or opacity changes.
  ///
  /// Setting a new renderer clears the color set through [setColor], so the
  /// text is drawn in the color of the new renderer's style.
  T get textRenderer => _textRenderer;
  T _textRenderer = textRenderer ?? TextRendererFactory.createDefault<T>();
  set textRenderer(T textRenderer) {
    _textRenderer = textRenderer;
    _color = null;
    _updateColoredTextRenderer();
    _updatePaintedTextRenderer();
    updateBounds();
  }

  /// The color set through [setColor], which replaces the text color of
  /// [textRenderer].
  Color? _color;
  bool _hasPaintChanged = false;

  /// [textRenderer] with the color set through [setColor] applied, but not
  /// the rest of the [paint].
  @internal
  T get coloredTextRenderer => _coloredTextRenderer;
  late T _coloredTextRenderer;

  /// [coloredTextRenderer] with the [paint] of the component applied, which
  /// is what the text is drawn with.
  ///
  /// It is derived from [textRenderer] again on every change, so the paint
  /// never compounds across changes.
  @internal
  T get paintedTextRenderer => _paintedTextRenderer;
  late T _paintedTextRenderer;

  void _updateColoredTextRenderer() {
    final color = _color;
    _coloredTextRenderer = color == null
        ? _textRenderer
        : _textRenderer.copyWithColor(color.withValues(alpha: 1)) as T;
  }

  void _updatePaintedTextRenderer() {
    _paintedTextRenderer = _hasPaintChanged
        ? _coloredTextRenderer.copyWithPaint(paint) as T
        : _coloredTextRenderer;
  }

  /// Changes the color of the text, or of the paint with [paintId] when it
  /// is given.
  ///
  /// The color replaces the text color of [textRenderer] and its opacity
  /// becomes the opacity of the component, while opacity changes, for
  /// example from an `OpacityEffect`, keep the color that was set.
  @override
  void setColor(Color color, {Object? paintId}) {
    if (paintId == null) {
      _color = color;
      _updateColoredTextRenderer();
    }
    super.setColor(color, paintId: paintId);
  }

  late InlineTextElement _textElement;

  void _updateElement() {
    _textElement = _paintedTextRenderer.format(_text);
    _textElement.translate(0, _textElement.metrics.ascent);
  }

  @internal
  void updateBounds() {
    _updateElement();
    final measurements = _textElement.metrics;
    size.setValues(measurements.width, measurements.height);
  }

  @override
  void render(Canvas canvas) {
    _textElement.draw(canvas);
  }

  @override
  void onChanged() {
    _hasPaintChanged = true;
    _updatePaintedTextRenderer();
    _updateElement();
  }
}
