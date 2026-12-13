import 'package:flame_studio/component_editor/widgets/property_editors/number_field.dart';
import 'package:flame_studio/component_editor/widgets/property_editors/property_section.dart';
import 'package:flame_studio/repositories/repositories.dart';
import 'package:material_ui/material_ui.dart';

/// {@template corner_radius_editor}
/// Edits a [ComponentCornerRadius]. Used by every [RoundedComponent].
/// {@endtemplate}
class const CornerRadiusEditor({
  /// The current corner radius.
  required final ComponentCornerRadius value,

  /// Called with the edited corner radius.
  required final ValueChanged<ComponentCornerRadius> onChanged,
  super.key,
}) extends StatelessWidget {
  /// {@macro corner_radius_editor}
  this;

  @override
  Widget build(BuildContext context) {
    return PropertySection(
      title: 'Corners',
      children: [
        NumberField(
          label: 'Corner radius',
          value: value.radius,
          onChanged: (radius) => onChanged(value.copyWith(radius: radius)),
        ),
      ],
    );
  }
}
