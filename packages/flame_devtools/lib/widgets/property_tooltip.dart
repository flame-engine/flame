import 'package:flame_devtools/material.dart';

/// A tooltip that describes a property of a component, see
/// `PropertyDescriptions`.
///
/// It waits a moment before it is shown, so that tooltips don't pop up while
/// the pointer moves across the form, and wraps long descriptions.
class const PropertyTooltip({
  required final String message,
  required final Widget child,
  super.key,
}) extends StatelessWidget {
  static const _waitDuration = Duration(milliseconds: 500);
  static const _maxWidth = 320.0;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: message,
      waitDuration: _waitDuration,
      constraints: const BoxConstraints(maxWidth: _maxWidth),
      child: child,
    );
  }
}
