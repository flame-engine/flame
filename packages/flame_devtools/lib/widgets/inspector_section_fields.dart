import 'package:flame_devtools/component_inspector_snapshot.dart';
import 'package:flame_devtools/material.dart';
import 'package:flame_devtools/widgets/anchor_picker.dart';
import 'package:flame_devtools/widgets/incremental_number_form_field.dart';
import 'package:flame_devtools/widgets/live_text_form_field.dart';
import 'package:flame_devtools/widgets/property_tooltip.dart';

/// A section from an inspector of the game, with a field for each property
/// that depends on its type.
class const InspectorSectionFields({
  required final int componentId,
  required final InspectorSectionSnapshot section,

  /// Sets the property with the given name, and completes when the [section]
  /// has been read again. It throws if the game rejects the value.
  required final Future<void> Function(String property, String value) onChanged,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = section.error;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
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
            key: ValueKey((componentId, section.title, property.name)),
            property: property,
            onChanged: (value) => onChanged(property.name, value),
          ),
      ],
    );
  }
}

class const _InspectorPropertyField({
  required final InspectorPropertySnapshot property,
  required final Future<void> Function(String value) onChanged,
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
  String get _label => _property.label ?? _property.name;

  Future<void> _set(String value) async {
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
          _buildEditable(theme)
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
      _ => _buildReadOnly(theme),
    };
  }

  Widget _buildVector2() {
    final [x, y] = _property.value! as List;
    return Row(
      children: [
        IncrementalNumberFormField<double>(
          label: 'X',
          tooltip: _property.description,
          initialValue: InspectorPropertySnapshot.parseDouble(x),
          scrubStep: 1,
          showsValueAfterSending: true,
          // The other coordinate is left out, so that it keeps the value that
          // it has in the game.
          onChanged: (value) => _set('$value,'),
        ),
        const SizedBox(width: 8),
        IncrementalNumberFormField<double>(
          label: 'Y',
          tooltip: _property.description,
          initialValue: InspectorPropertySnapshot.parseDouble(y),
          scrubStep: 1,
          showsValueAfterSending: true,
          onChanged: (value) => _set(',$value'),
        ),
      ],
    );
  }

  Widget _buildReadOnly(ThemeData theme) {
    return _withTooltip(
      Text('$_label: ${_property.value}', style: theme.textTheme.bodyMedium),
    );
  }

  Widget _withLabel(ThemeData theme, Widget field) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _withTooltip(Text(_label, style: theme.textTheme.bodyMedium)),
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
