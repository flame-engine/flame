import 'package:flame_studio/component_editor/bloc/component_editor_bloc.dart';
import 'package:flame_studio/component_editor/widgets/component_type_icon.dart';
import 'package:flame_studio/component_editor/widgets/duplicate_component_dialog.dart';
import 'package:flame_studio/component_editor/widgets/properties_panel.dart';
import 'package:flame_studio/repositories/repositories.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yaru/yaru.dart';

/// {@template component_tree_panel}
/// Shows the component being edited and the components inside it as a
/// tree.
///
/// Tapping a node selects it, so the properties panel edits it. New
/// components are added inside the selected node, unless it is a hitbox,
/// which can't have children. Every child can be duplicated with the button
/// on its row, which asks for the name of the copy.
/// {@endtemplate}
class const ComponentTreePanel({super.key}) extends StatelessWidget {
  /// {@macro component_tree_panel}
  this;

  @override
  Widget build(BuildContext context) {
    final (component, selectedPath) = context
        .select<ComponentEditorBloc, (ComponentData, List<int>)>(
          (bloc) => (bloc.state.component, bloc.state.selectedPath),
        );
    final bloc = context.read<ComponentEditorBloc>();
    final nodes = _flatten(component, const []).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Components',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              YaruPopupMenuButton<ComponentEditorChildAdded>(
                tooltip: 'Add child',
                // Wide enough for the longest entry, a polygon hitbox and
                // its shape.
                constraints: const BoxConstraints(maxWidth: 320),
                enabled: component.nodeAt(selectedPath) is! HitboxComponent,
                onSelected: bloc.add,
                itemBuilder: (_) => [
                  for (final type in ComponentType.values)
                    if (type.hasVertices)
                      // One entry per shape a new polygon can start with.
                      for (final shape in PolygonShape.values)
                        PopupMenuItem(
                          value: ComponentEditorChildAdded(
                            type,
                            polygonShape: shape,
                          ),
                          child: _MenuEntry(
                            type: type,
                            label:
                                '${type.label} (${shape.label.toLowerCase()})',
                          ),
                        )
                    else
                      PopupMenuItem(
                        value: ComponentEditorChildAdded(type),
                        child: _MenuEntry(type: type, label: type.label),
                      ),
                ],
                child: const Icon(YaruIcons.plus),
              ),
              YaruIconButton(
                tooltip: 'Remove',
                icon: const Icon(YaruIcons.trash),
                onPressed: selectedPath.isEmpty
                    ? null
                    : () => bloc.add(ComponentEditorNodeRemoved(selectedPath)),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            children: [
              for (final (path, node) in nodes)
                YaruMasterTile(
                  key: ValueKey(path.join('.')),
                  selected: listEquals(path, selectedPath),
                  padding: EdgeInsetsDirectional.only(
                    start: 8.0 + path.length * 16,
                    end: 8,
                  ),
                  leading: ComponentTypeIcon(node.type, size: 18),
                  title: Text(node.name),
                  // The root is the component itself: it is duplicated
                  // from the project.
                  trailing: path.isEmpty
                      ? null
                      : YaruIconButton(
                          tooltip: 'Duplicate',
                          icon: const Icon(YaruIcons.copy, size: 18),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _duplicate(context, path),
                        ),
                  onTap: () => bloc.add(ComponentEditorNodeSelected(path)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Asks for the name of a copy of the node at [path], and adds it.
  static Future<void> _duplicate(BuildContext context, List<int> path) async {
    final bloc = context.read<ComponentEditorBloc>();
    String? validate(String name) {
      final state = bloc.state;
      return PropertiesPanel.nameError(
        state.component.validateDuplicateName(
          path,
          name,
          takenClassNames: state.takenClassNames.keys.toSet(),
        ),
      );
    }

    final name = await DuplicateComponentDialog.show(
      context,
      initialName: bloc.state.component.duplicateName(
        path,
        takenClassNames: bloc.state.takenClassNames.keys.toSet(),
      ),
      validator: validate,
    );
    if (name != null) {
      bloc.add(ComponentEditorNodeDuplicated(path, name));
    }
  }

  static Iterable<(List<int>, ComponentData)> _flatten(
    ComponentData node,
    List<int> path,
  ) sync* {
    yield (path, node);
    for (final (index, child) in node.children.indexed) {
      yield* _flatten(child, [...path, index]);
    }
  }
}

/// An entry of the add child menu: the icon and the label of a type.
class const _MenuEntry({
  required final ComponentType type,
  required final String label,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: 12,
      children: [
        ComponentTypeIcon(type, size: 18),
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}
