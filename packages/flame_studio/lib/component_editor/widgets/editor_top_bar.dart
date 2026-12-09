import 'package:flame_studio/component_editor/bloc/component_editor_bloc.dart';
import 'package:flame_studio/palette/palette.dart';
import 'package:flame_studio/repositories/repositories.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yaru/yaru.dart';

/// {@template editor_top_bar}
/// The bar below the title bar, above the editor panels, with the save
/// button and the actions that concern the whole project, such as managing
/// its palette.
/// {@endtemplate}
class const EditorTopBar({
  /// The project the edited component belongs to.
  required final Project project,
  super.key,
}) extends StatelessWidget {
  /// {@macro editor_top_bar}
  this;

  /// Height of the bar.
  static const height = 40.0;

  Future<void> _openPalette(BuildContext context) async {
    final bloc = context.read<ComponentEditorBloc>();
    final palette = await PaletteDialog.show(
      context,
      project: project,
      component: bloc.state.component,
    );
    // The editor may have been closed meanwhile.
    if (palette != null && context.mounted) {
      bloc.add(ComponentEditorPaletteChanged(palette));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colorScheme.surfaceContainer,
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            const SizedBox(width: 8),
            const _SaveButton(),
            const VerticalDivider(width: 16, indent: 8, endIndent: 8),
            YaruIconButton(
              tooltip: 'Palette',
              iconSize: 20,
              icon: const Icon(YaruIcons.colors),
              onPressed: () => _openPalette(context),
            ),
          ],
        ),
      ),
    );
  }
}

/// Saves the component, enabled only while it has changes that can be
/// saved.
class const _SaveButton() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final canSave = context.select<ComponentEditorBloc, bool>(
      (bloc) => bloc.state.canSave,
    );
    return YaruIconButton(
      tooltip: 'Save',
      iconSize: 20,
      icon: const Icon(YaruIcons.floppy),
      onPressed: canSave
          ? () => context.read<ComponentEditorBloc>().add(
              const ComponentEditorSaveRequested(),
            )
          : null,
    );
  }
}
