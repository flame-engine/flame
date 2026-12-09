/// Descriptions of the editable properties of a component, which are shown as
/// tooltips on their fields, see `PropertyTooltip`.
abstract final class PropertyDescriptions() {
  static const priority =
      'The order of the component among its siblings. A component with a '
      'higher priority is rendered on top of siblings with a lower priority. '
      'The default is 0.';

  static const positionX =
      "The x coordinate of the component's anchor, relative to its parent.";

  static const positionY =
      "The y coordinate of the component's anchor, relative to its parent. "
      'The y axis points down.';

  static const width =
      'The width of the component, before its scale is applied.';

  static const height =
      'The height of the component, before its scale is applied.';

  static const angle =
      'The rotation of the component around its anchor, in degrees, relative '
      "to its parent's angle. A positive angle rotates it clockwise.";

  static const scaleX =
      'How much the component and its children are scaled horizontally. 1 is '
      'the original size, and a negative value flips the component '
      'horizontally.';

  static const scaleY =
      'How much the component and its children are scaled vertically. 1 is '
      'the original size, and a negative value flips the component '
      'vertically.';

  static const anchor =
      'The point within the component that its position refers to, and that '
      'it is rotated around.';

  static const text =
      'The text of the text component. It is changed in the running game '
      'while you type.';

  static const isVisible =
      'Whether the component and its children are rendered. A hidden '
      'component is still updated and still receives events.';

  static const opacity =
      'The opacity of the paint of the component, from 0 (fully transparent) '
      'to 1 (fully opaque). It does not change the opacity of its children.';

  /// Added to the description of a field whose label can be dragged to change
  /// its value.
  static const scrubHint = 'Drag the label left or right to change the value.';
}
