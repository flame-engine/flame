import 'package:flame/game.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Finds the widget that a real touch at [globalPosition] would go to instead
/// of the [game], for example the barrier of a modal bottom sheet or a button
/// in an overlay that is on top of the game.
///
/// Returns null if the game would receive the touch, or if it isn't attached to
/// a `GameWidget`, and `nothing` if no widget would receive it. The widget is
/// described by its type, where the closest one that was created by the app is
/// preferred over the ones that Flutter builds internally.
String? widgetBlocking(FlameGame game, Offset globalPosition) {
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
  if (result.path.any((entry) => identical(entry.target, game.renderBox))) {
    return null;
  }

  final target = result.path.first.target;
  if (target is! RenderBox) {
    return 'nothing';
  }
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
