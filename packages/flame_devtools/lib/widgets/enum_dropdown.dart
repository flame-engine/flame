import 'package:flame_devtools/material.dart';

/// A dropdown for choosing one of the [values] of an enum by its name, or null
/// if it [isNullable].
class const EnumDropdown({
  /// The current value, which is also shown if it isn't one of the [values].
  required final String? value,

  required final List<String> values,
  required final ValueChanged<String?> onChanged,
  final bool isNullable = false,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // The dropdown requires that the current value is one of the items, and
    // that all of the items are different.
    final items = {if (isNullable) null, ...values, value};
    return DropdownButton<String?>(
      value: value,
      isDense: true,
      isExpanded: true,
      items: [
        for (final item in items)
          DropdownMenuItem(
            value: item,
            enabled: item == null || values.contains(item),
            // No enum value can be named null, since it is a reserved word.
            child: Text(item ?? 'null', overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
    );
  }
}
