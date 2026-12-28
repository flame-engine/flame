import 'package:flame/game.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The kinds of pointer input that a widget can keep the game from receiving.
enum PointerInput(
  /// The recognizers that win this input from the game when they belong to a
  /// widget in front of it, since the innermost one wins.
  final Set<Type> _recognizers,
) {
  tap({TapGestureRecognizer}),
  drag({
    PanGestureRecognizer,
    ScaleGestureRecognizer,
    HorizontalDragGestureRecognizer,
    VerticalDragGestureRecognizer,
  }),
  scroll({}),
}

/// Finds the widget that a real touch at [globalPosition] would go to instead
/// of the [game], for example the barrier of a modal bottom sheet or a button
/// in an overlay that is on top of the game.
///
/// A widget that is part of the game, like the one of a `WidgetComponent`, or
/// that is translucent, doesn't keep the game from being hit. It is only
/// returned if it handles this kind of [input] itself, for example a button for
/// a tap.
///
/// Returns null if the game would receive the touch, or if it isn't attached to
/// a `GameWidget`, and `nothing` if no widget would receive it. The widget is
/// described by its type, where the closest one that was created by the app is
/// preferred over the ones that Flutter builds internally.
String? widgetBlocking(
  FlameGame game,
  Offset globalPosition,
  PointerInput input,
) {
  if (!game.isAttached) {
    return null;
  }
  final gameElement = game.renderBox.buildContext as Element;
  final view = View.maybeOf(gameElement);
  if (view == null) {
    return null;
  }

  final result = HitTestResult();
  RendererBinding.instance.hitTestInView(result, globalPosition, view.viewId);
  final targets = result.path.map((entry) => entry.target).toList();
  final gameIndex = targets.indexOf(game.renderBox);
  if (gameIndex != -1) {
    final handler = targets
        .take(gameIndex)
        .whereType<RenderPointerListener>()
        .where((listener) => _handles(listener, input))
        .firstOrNull;
    return handler == null ? null : _describe(handler, gameElement);
  }

  final target = targets.first;
  return target is RenderBox ? _describe(target, gameElement) : 'nothing';
}

/// Whether the [listener] belongs to a widget that handles this kind of
/// [input].
bool _handles(RenderPointerListener listener, PointerInput input) {
  if (input == PointerInput.scroll) {
    return listener.onPointerSignal != null;
  }
  final creator = listener.debugCreator;
  if (creator is! DebugCreator) {
    // The creators are only known in debug mode.
    return false;
  }
  final detector = creator.element
      .findAncestorWidgetOfExactType<RawGestureDetector>();
  return listener.onPointerDown != null &&
      (detector?.gestures.keys.any(input._recognizers.contains) ?? false);
}

/// The type of the widget that created [target].
String _describe(RenderBox target, Element gameElement) {
  final creator = target.debugCreator;
  if (creator is! DebugCreator) {
    // The creators are only known in debug mode.
    return '${target.runtimeType}';
  }

  final gameAncestors = {gameElement};
  gameElement.visitAncestorElements(gameAncestors.add);
  final elements = [creator.element];
  creator.element.visitAncestorElements((ancestor) {
    if (gameAncestors.contains(ancestor)) {
      return false;
    }
    elements.add(ancestor);
    return true;
  });
  final widgets = elements.map((element) => element.widget);
  final widget =
      widgets.where(debugIsWidgetLocalCreation).firstOrNull ??
      widgets.whereType<ModalBarrier>().firstOrNull ??
      widgets.first;
  return '${widget.runtimeType}';
}
