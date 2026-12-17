import 'package:flame_studio/component_editor/widgets/property_editors/name_field.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yaru/yaru.dart';

/// {@template duplicate_component_dialog}
/// Asks the user for the name of the copy of a component of the tree,
/// starting from [initialName].
///
/// Names rejected by [validator] show its message and can't be confirmed.
/// Pops with the entered name, or `null` if cancelled.
/// {@endtemplate}
class const DuplicateComponentDialog({
  /// The name proposed for the copy.
  required final String initialName,

  /// Checks the typed name.
  required final NameValidator validator,
  super.key,
}) extends StatefulWidget {
  /// {@macro duplicate_component_dialog}
  this;

  /// Shows the dialog and returns the entered name, or `null` if cancelled.
  static Future<String?> show(
    BuildContext context, {
    required String initialName,
    required NameValidator validator,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => DuplicateComponentDialog(
        initialName: initialName,
        validator: validator,
      ),
    );
  }

  @override
  State<DuplicateComponentDialog> createState() =>
      _DuplicateComponentDialogState();
}

class _DuplicateComponentDialogState() extends State<DuplicateComponentDialog> {
  late final _controller = TextEditingController(text: widget.initialName)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initialName.length,
    );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text;
    if (widget.validator(name) == null) {
      Navigator.of(context).pop(name);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: _controller,
      builder: (context, value, _) {
        final error = widget.validator(value.text);
        return AlertDialog(
          titlePadding: EdgeInsets.zero,
          title: const YaruDialogTitleBar(title: Text('Duplicate component')),
          content: SizedBox(
            width: 320,
            child: TextField(
              controller: _controller,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Name',
                errorText: error,
                errorMaxLines: 2,
              ),
              onSubmitted: (_) => _submit(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: error == null ? _submit : null,
              child: const Text('Duplicate'),
            ),
          ],
        );
      },
    );
  }
}
