import 'package:flame_studio/repositories/repositories.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yaru/yaru.dart';

/// {@template delete_component_dialog}
/// Asks the user to confirm the deletion of a [ComponentData].
///
/// Pops with `true` when confirmed.
/// {@endtemplate}
class const DeleteComponentDialog({
  /// The component to delete.
  required final ComponentData component,
  super.key,
}) extends StatelessWidget {
  /// {@macro delete_component_dialog}
  this;

  /// Shows the dialog and returns whether the deletion was confirmed.
  static Future<bool> show(
    BuildContext context,
    ComponentData component,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DeleteComponentDialog(component: component),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      titlePadding: EdgeInsets.zero,
      title: const YaruDialogTitleBar(title: Text('Delete component')),
      content: Text('Delete "${component.name}"? This cannot be undone.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Delete'),
        ),
      ],
    );
  }
}
