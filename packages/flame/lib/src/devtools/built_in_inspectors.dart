import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/src/devtools/component_inspector.dart';
import 'package:flame/src/devtools/connectors/text_component_connector.dart';

/// The inspectors for the properties of the components in Flame, in the order
/// that their sections are shown in the devtools extension.
///
/// Their sections come before the ones of the inspectors that are registered
/// by games and other packages.
const builtInInspectors = <ComponentInspector>[
  _inspectPriority,
  _inspectPosition,
  _inspectSize,
  _inspectAngle,
  _inspectScale,
  _inspectAnchor,
  _inspectText,
  _inspectRendering,
];

InspectorSection _inspectPriority(Component component) {
  return InspectorSection(
    title: 'Priority',
    properties: [
      IntProperty(
        'priority',
        label: 'Priority',
        description:
            'The order of the component among its siblings. A component with a '
            'higher priority is rendered on top of siblings with a lower '
            'priority. The default is 0.',
        get: () => component.priority,
        set: (value) => component.priority = value,
      ),
    ],
  );
}

InspectorSection? _inspectPosition(Component component) {
  if (component is! PositionComponent) {
    return null;
  }
  return InspectorSection(
    title: 'Position',
    properties: [
      Vector2Property(
        'position',
        label: 'Position',
        xDescription:
            "The x coordinate of the component's anchor, relative to its "
            'parent.',
        yDescription:
            "The y coordinate of the component's anchor, relative to its "
            'parent. The y axis points down.',
        get: () => component.position,
        set: (value) => component.position = value,
      ),
    ],
  );
}

InspectorSection? _inspectSize(Component component) {
  if (component is! PositionComponent) {
    return null;
  }
  return InspectorSection(
    title: 'Size',
    properties: [
      Vector2Property(
        'size',
        label: 'Size',
        xLabel: 'Width',
        yLabel: 'Height',
        xDescription:
            'The width of the component, before its scale is applied.',
        yDescription:
            'The height of the component, before its scale is applied.',
        get: () => component.size,
        set: (value) => component.size = value,
      ),
    ],
  );
}

InspectorSection? _inspectAngle(Component component) {
  if (component is! PositionComponent) {
    return null;
  }
  return InspectorSection(
    title: 'Angle',
    properties: [
      DoubleProperty(
        'degrees',
        label: 'Degrees',
        description:
            'The rotation of the component around its anchor, in degrees, '
            "relative to its parent's angle. A positive angle rotates it "
            'clockwise.',
        // Rounding hides the floating point error of the conversion, so that
        // an angle that is set to 30 degrees isn't 29.999999999999996.
        get: () => _round(component.angle * 180 / pi, 4),
        set: (value) => component.angle = value * pi / 180,
      ),
    ],
  );
}

InspectorSection? _inspectScale(Component component) {
  if (component is! PositionComponent) {
    return null;
  }
  return InspectorSection(
    title: 'Scale',
    properties: [
      Vector2Property(
        'scale',
        label: 'Scale',
        xDescription:
            'How much the component and its children are scaled horizontally. '
            '1 is the original size, and a negative value flips the component '
            'horizontally.',
        yDescription:
            'How much the component and its children are scaled vertically. 1 '
            'is the original size, and a negative value flips the component '
            'vertically.',
        step: 0.01,
        get: () => component.scale,
        set: (value) => component.scale = value,
      ),
    ],
  );
}

InspectorSection? _inspectAnchor(Component component) {
  if (component is! PositionComponent) {
    return null;
  }
  return InspectorSection(
    title: 'Anchor',
    properties: [
      AnchorProperty(
        'anchor',
        label: 'Anchor',
        description:
            'The point within the component that its position refers to, and '
            'that it is rotated around.',
        get: () => component.anchor,
        set: (value) => component.anchor = value,
      ),
    ],
  );
}

InspectorSection? _inspectText(Component component) {
  if (component is! TextComponent) {
    return null;
  }
  return InspectorSection(
    title: 'Text',
    properties: [
      StringProperty(
        'text',
        label: 'Text',
        description:
            'The text of the text component. It is changed in the running '
            'game while you type.',
        get: () => component.text,
        set: (value) => TextComponentConnector.changeText(component, value),
      ),
    ],
  );
}

InspectorSection? _inspectRendering(Component component) {
  if (component is! HasVisibility && component is! HasPaint) {
    return null;
  }
  return InspectorSection(
    title: 'Rendering',
    properties: [
      if (component is HasVisibility)
        BoolProperty(
          'isVisible',
          label: 'Visible',
          description:
              'Whether the component and its children are rendered. A hidden '
              'component is still updated and still receives events.',
          get: () => component.isVisible,
          set: (value) => component.isVisible = value,
        ),
      if (component is HasPaint)
        DoubleProperty(
          'opacity',
          label: 'Opacity',
          description:
              'The opacity of the paint of the component, from 0 (fully '
              'transparent) to 1 (fully opaque). It does not change the '
              'opacity of its children.',
          step: 0.01,
          min: 0,
          max: 1,
          // The paint stores its alpha as one of 256 steps, so 0.25 comes back
          // as 0.2509803921568627.
          get: () => _round(component.opacity, 2),
          set: (value) => component.opacity = value,
        ),
    ],
  );
}

double _round(double value, int fractionDigits) {
  return double.parse(value.toStringAsFixed(fractionDigits));
}
