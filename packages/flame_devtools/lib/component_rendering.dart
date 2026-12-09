/// How a component is rendered, as it is reported in the `attributes` of the
/// component by the game.
///
/// A value is null when the component doesn't have the mixin that it belongs
/// to, so that the extension only shows the fields that apply.
class const ComponentRendering({
  /// Whether a component with `HasVisibility` is visible.
  final bool? isVisible,

  /// The opacity of the paint of a component with `HasPaint`, from 0 to 1.
  final double? opacity,
}) {
  factory ComponentRendering.fromAttributes(Map<String, dynamic> attributes) {
    return ComponentRendering(
      isVisible: attributes['isVisible'] as bool?,
      opacity: (attributes['opacity'] as num?)?.toDouble(),
    );
  }

  /// Whether the component has any of the rendering properties, which are
  /// found in its [attributes].
  static bool appliesTo(Map<String, dynamic> attributes) {
    return attributes.containsKey('isVisible') ||
        attributes.containsKey('opacity');
  }
}
