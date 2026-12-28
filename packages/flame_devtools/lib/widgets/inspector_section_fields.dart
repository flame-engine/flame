import 'package:flame_devtools/component_inspector_snapshot.dart';
import 'package:flame_devtools/material.dart';
import 'package:flame_devtools/widgets/anchor_picker.dart';
import 'package:flame_devtools/widgets/color_form_field.dart';
import 'package:flame_devtools/widgets/enum_dropdown.dart';
import 'package:flame_devtools/widgets/incremental_number_form_field.dart';
import 'package:flame_devtools/widgets/live_text_form_field.dart';
import 'package:flame_devtools/widgets/property_tooltip.dart';

/// A section from an inspector of the game, with a field for each property
/// that depends on its type.
///
/// If the section only has one property and that has the same label as the
/// title, the label is used as the title instead of showing the text twice.
class const InspectorSectionFields({
  required final int componentId,
  required final InspectorSectionSnapshot section,

  /// Sets the property with the given name, to null if the value is null, and
  /// completes when the [section] has been read again. It throws if the game
  /// rejects the value.
  required final Future<void> Function(String property, String? value)
  onChanged,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = section.error;
    final isTitledByProperty =
        section.properties.length == 1 &&
        section.properties.single.displayLabel == section.title;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        if (!isTitledByProperty)
          Text(section.title, style: theme.textTheme.labelLarge),
        if (error != null)
          Text(
            'The inspector failed: $error',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        for (final property in section.properties)
          _InspectorPropertyField(
            // The state of the fields belongs to the property of this
            // component, so it isn't reused for another one.
            key: ValueKey((
              componentId,
              section.isBuiltIn,
              section.title,
              property.name,
            )),
            property: property,
            isTitle: isTitledByProperty,
            onChanged: (value) => onChanged(property.name, value),
          ),
      ],
    );
  }
}

class const _InspectorPropertyField({
  required final InspectorPropertySnapshot property,

  /// Whether the label is also the title of the section.
  required final bool isTitle,
  required final Future<void> Function(String? value) onChanged,
  super.key,
}) extends StatefulWidget {
  @override
  State<_InspectorPropertyField> createState() =>
      _InspectorPropertyFieldState();
}

class _InspectorPropertyFieldState() extends State<_InspectorPropertyField> {
  /// Why the last value couldn't be set, or null if it was set.
  String? _setError;

  InspectorPropertySnapshot get _property => widget.property;
  String get _label => _property.displayLabel;

  Future<void> _set(String? value) async {
    String? setError;
    try {
      await widget.onChanged(value);
    } on InspectorPropertyException catch (error) {
      setError = error.message;
    } on Object {
      setError = 'Could not set $_label';
    }
    if (mounted && setError != _setError) {
      setState(() => _setError = setError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = _property.error;
    final setError = _setError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (error != null)
          _withTooltip(
            Text(
              '$_label: $error',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          )
        else if (_property.isEditable)
          _buildField(theme)
        else
          _buildReadOnly(theme),
        if (setError != null)
          Text(
            setError,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
      ],
    );
  }

  Widget _buildField(ThemeData theme) {
    if (_property.value == null && _initialValue != null) {
      return _withNullButton(_buildReadOnly(theme));
    }
    final field = _buildEditable(theme);
    return switch (_property.type) {
      // These have their label in the field, the others have the button next to
      // their label.
      'double' || 'int' || 'bool' => _withNullButton(field),
      _ => field,
    };
  }

  /// Adds a button to [child] that sets the property to null, or to a value
  /// that can be edited if it is null, if the property is nullable.
  Widget _withNullButton(Widget child) {
    final initialValue = _initialValue;
    if (!_property.isNullable || initialValue == null) {
      return child;
    }
    final isNull = _property.value == null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The number fields would otherwise take the whole width, and move the
        // button away from them.
        Flexible(child: IntrinsicWidth(child: child)),
        IconButton(
          tooltip: isNull ? 'Set a value' : 'Set to null',
          visualDensity: VisualDensity.compact,
          iconSize: 16,
          icon: Icon(isNull ? Icons.edit : Icons.clear),
          onPressed: () => _set(isNull ? initialValue : null),
        ),
      ],
    );
  }

  /// The value that a property that is null is set to before it is edited, or
  /// null if there is no button for that, since the type isn't known or since
  /// its field can show null itself.
  String? get _initialValue {
    return switch (_property.type) {
      'double' => '${_closestToZero.toDouble()}',
      'int' => '${_closestToZero.toInt()}',
      'bool' => 'false',
      'string' => '',
      'vector2' => '0,0',
      'anchor' => 'topLeft',
      'color' => '#FFFFFFFF',
      _ => null,
    };
  }

  num get _closestToZero {
    final min = _property.min;
    final max = _property.max;
    return min != null && min > 0
        ? min
        : max != null && max < 0
        ? max
        : 0;
  }

  Widget _buildEditable(ThemeData theme) {
    return switch (_property.type) {
      'double' => IncrementalNumberFormField<double>(
        label: _label,
        tooltip: _property.description,
        initialValue: InspectorPropertySnapshot.parseDouble(_property.value),
        scrubStep: _property.step?.toDouble() ?? 1,
        min: _property.min?.toDouble(),
        max: _property.max?.toDouble(),
        showsValueAfterSending: true,
        onChanged: (value) => _set('$value'),
      ),
      'int' => IncrementalNumberFormField<int>(
        label: _label,
        tooltip: _property.description,
        initialValue: _property.value! as int,
        scrubStep: 1,
        min: _property.min?.toInt(),
        max: _property.max?.toInt(),
        showsValueAfterSending: true,
        onChanged: (value) => _set('$value'),
      ),
      'bool' => _withTooltip(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(
              value: _property.value! as bool,
              onChanged: (value) => _set('${value ?? false}'),
            ),
            Text(_label, style: theme.textTheme.bodyMedium),
          ],
        ),
      ),
      'string' => _withLabel(
        theme,
        LiveTextFormField(
          value: _property.value! as String,
          showsValueAfterSending: true,
          onChanged: _set,
        ),
      ),
      'vector2' => _withLabel(theme, _buildVector2()),
      'anchor' => _withLabel(
        theme,
        AnchorPicker(anchor: _property.value! as String, onSelected: _set),
      ),
      'enum' => _withLabel(
        theme,
        EnumDropdown(
          value: _property.value as String?,
          values: _property.enumValues,
          isNullable: _property.isNullable,
          onChanged: _set,
        ),
      ),
      'color' => _withLabel(
        theme,
        ColorFormField(value: _property.value! as String, onChanged: _set),
      ),
      _ => _buildReadOnly(theme),
    };
  }

  Widget _buildVector2() {
    final [x, y] = _property.value! as List;
    final step = _property.step?.toDouble() ?? 1;
    return Row(
      children: [
        IncrementalNumberFormField<double>(
          label: _property.xLabel ?? 'X',
          tooltip: _property.xDescription ?? _property.description,
          initialValue: InspectorPropertySnapshot.parseDouble(x),
          scrubStep: step,
          showsValueAfterSending: true,
          // The other coordinate is left out, so that it keeps the value that
          // it has in the game.
          onChanged: (value) => _set('$value,'),
        ),
        const SizedBox(width: 8),
        IncrementalNumberFormField<double>(
          label: _property.yLabel ?? 'Y',
          tooltip: _property.yDescription ?? _property.description,
          initialValue: InspectorPropertySnapshot.parseDouble(y),
          scrubStep: step,
          showsValueAfterSending: true,
          onChanged: (value) => _set(',$value'),
        ),
      ],
    );
  }

  Widget _buildReadOnly(ThemeData theme) {
    final value = _property.value;
    final text = Text('$_label: $value', style: theme.textTheme.bodyMedium);
    final color = _property.type == 'color' && value is String
        ? ColorFormField.parse(value)
        : null;
    return _withTooltip(
      color == null
          ? text
          : Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                ColorSwatchBox(color: color),
                Flexible(child: text),
              ],
            ),
    );
  }

  Widget _withLabel(ThemeData theme, Widget field) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _withNullButton(
          _withTooltip(
            Text(
              _label,
              style: widget.isTitle
                  ? theme.textTheme.labelLarge
                  : theme.textTheme.bodyMedium,
            ),
          ),
        ),
        field,
      ],
    );
  }

  Widget _withTooltip(Widget child) {
    final description = _property.description;
    return description == null
        ? child
        : PropertyTooltip(message: description, child: child);
  }
}
