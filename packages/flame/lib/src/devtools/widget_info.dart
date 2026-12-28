import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// What a widget that is reported by [WidgetInfo] is.
enum WidgetKind() {
  /// A text that can't be tapped or edited.
  text,

  /// A widget that reacts to taps, or that would if it was enabled.
  button,

  /// A text field.
  field,

  /// Any other widget, which is only reported when it is searched for.
  widget,
}

/// A Flutter widget on the screen, for the service extensions that let the
/// Flame CLI read and use the widgets around the game.
class WidgetInfo({
  /// The element of the widget that the user or Flutter would name, for
  /// example of a `FilledButton` and not of the gesture detector in it.
  required final Element element,
  required final WidgetKind kind,

  /// The texts that the widget shows, without the ones of the buttons and the
  /// fields within it.
  final List<String> texts = const [],

  /// The tooltip or semantic label of a button, or the label, hint or
  /// placeholder of a text field.
  final String? label,

  /// Whether a button or a field can be used.
  final bool enabled = true,

  /// The state of a checkbox, a radio button or a switch.
  final bool? checked,

  /// Whether a button, such as a tab, is the selected one.
  final bool selected = false,

  /// The state of the text field that is the widget, or is within it.
  final EditableTextState? editable,
}) {
  /// Whether the widget is a text field that can't be edited. It can still
  /// react to taps, for example to open a date picker, if it is [enabled].
  bool get isReadOnly => editable?.widget.readOnly ?? false;

  /// The identifier of the widget, which stays the same for as long as it is
  /// in the widget tree.
  int get id => element.hashCode;

  String get type => element.widget.runtimeType.toString();

  /// The value of the key of the widget, if it has a [ValueKey].
  String? get key => keyOf(element.widget);

  String get text => texts.join(' ');

  /// The content of the text field, or null for other widgets. An obscured
  /// text, such as a password, is replaced by dots.
  String? get value {
    final editable = this.editable;
    if (editable == null || kind != WidgetKind.field) {
      return null;
    }
    final value = editable.textEditingValue.text;
    return editable.widget.obscureText ? '•' * value.length : value;
  }

  /// The texts that the widget can be found by.
  Iterable<String> get searchableTexts {
    return [text, ...texts, ?label, ?value].where((text) => text.isNotEmpty);
  }

  static String? keyOf(Widget widget) {
    return switch (widget.key) {
      ValueKey<Object?>(:final value) => '$value',
      _ => null,
    };
  }

  /// Where the widget is.
  WidgetGeometry? get geometry => WidgetGeometry.of(element);

  Map<String, Object?> toJson() {
    final geometry = this.geometry;
    final rect = geometry?.rect;
    return {
      'id': id,
      'kind': kind.name,
      'type': type,
      'key': ?key,
      if (texts.isNotEmpty) 'text': text,
      'label': ?label,
      'value': ?value,
      if (rect != null) ...{
        'position': [rect.left, rect.top],
        'size': [rect.width, rect.height],
      },
      if (kind == WidgetKind.button || kind == WidgetKind.field)
        'enabled': enabled,
      if (kind == WidgetKind.field && isReadOnly) 'readOnly': true,
      'checked': ?checked,
      if (selected) 'selected': true,
      if (editable case final editable? when kind == WidgetKind.field)
        'focused': editable.widget.focusNode.hasFocus,
      'visible': geometry?.isVisible ?? false,
      'hittable': geometry?.isHittable ?? false,
    };
  }
}

/// Where a widget is in the view that shows it, in logical pixels.
class WidgetGeometry._(
  final RenderObject _renderObject,
  final FlutterView view,

  /// The whole rectangle of the widget, also the parts that aren't visible.
  final Rect rect,

  /// The part of [rect] that isn't clipped or outside of the view. It is empty
  /// when nothing of the widget is visible.
  final Rect visibleRect,
) {
  /// The geometry of the widget of [element], or null if it has none, for
  /// example because it hasn't been laid out yet.
  static WidgetGeometry? of(Element element) {
    final renderObject = element.mounted ? element.renderObject : null;
    if (renderObject == null || !renderObject.attached) {
      return null;
    }
    if (renderObject is RenderBox && !renderObject.hasSize) {
      return null;
    }
    if (renderObject is RenderSliver && renderObject.geometry == null) {
      return null;
    }

    var rect = renderObject.paintBounds;
    Rect? visible = rect;
    var child = renderObject;
    while (true) {
      final parent = child.parent;
      if (parent == null) {
        return null;
      }
      if (parent is RenderView) {
        final bounds = Offset.zero & parent.size;
        return WidgetGeometry._(
          renderObject,
          parent.flutterView,
          rect,
          _intersect(visible, bounds) ?? Rect.zero,
        );
      }
      final transform = Matrix4.identity();
      parent.applyPaintTransform(child, transform);
      rect = MatrixUtils.transformRect(transform, rect);
      if (!parent.paintsChild(child)) {
        visible = null;
      }
      if (visible != null) {
        visible = _intersect(
          MatrixUtils.transformRect(transform, visible),
          parent.describeApproximatePaintClip(child),
        );
      }
      child = parent;
    }
  }

  static Rect? _intersect(Rect? rect, Rect? clip) {
    if (rect == null || clip == null) {
      return rect;
    }
    final result = rect.intersect(clip);
    return result.width <= 0 || result.height <= 0 ? null : result;
  }

  bool get isVisible => !visibleRect.isEmpty;

  /// The point that a tap on the widget goes to, the center of the part that
  /// is visible.
  Offset get target => visibleRect.center;

  /// Whether a tap on [target] reaches the widget, which it doesn't when
  /// something else, like a dialog, is in front of it.
  bool get isHittable {
    if (!isVisible) {
      return false;
    }
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, target, view.viewId);
    return result.path.any((entry) {
      final target = entry.target;
      return target is RenderObject && _isWithin(target);
    });
  }

  bool _isWithin(RenderObject target) {
    for (RenderObject? current = target; current != null;) {
      if (identical(current, _renderObject)) {
        return true;
      }
      current = current.parent;
    }
    return false;
  }
}
