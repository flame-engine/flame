import 'package:flame_studio/repositories/repositories.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yaru/yaru.dart';

/// {@template component_tile}
/// A list entry for a project [ComponentData], with edit and delete actions.
/// {@endtemplate}
class const ComponentTile({
  /// The component shown by this tile.
  required final ComponentData component,

  /// Called when the user wants to edit the component.
  required final VoidCallback onEdit,

  /// Called when the user wants to delete the component.
  required final VoidCallback onDelete,
  super.key,
}) extends StatelessWidget {
  /// {@macro component_tile}
  this;

  @override
  Widget build(BuildContext context) {
    return YaruMasterTile(
      leading: const Icon(YaruIcons.puzzle_piece),
      title: Text(component.name),
      onTap: onEdit,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          YaruIconButton(
            tooltip: 'Edit',
            icon: const Icon(YaruIcons.pen),
            onPressed: onEdit,
          ),
          YaruIconButton(
            tooltip: 'Delete',
            icon: const Icon(YaruIcons.trash),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
