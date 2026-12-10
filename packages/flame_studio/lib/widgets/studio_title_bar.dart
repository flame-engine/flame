import 'package:material_ui/material_ui.dart';
import 'package:yaru/yaru.dart';

/// {@template studio_title_bar}
/// The title bar of the window, drawn by the app: the page [title], the
/// page [actions] and the window buttons. It moves the window when dragged
/// and maximizes it when double clicked.
///
/// Pages that can be left show a back button before the title.
/// {@endtemplate}
class const StudioTitleBar({
  /// The title of the page.
  final Widget? title,

  /// The actions of the page, before the window buttons.
  final List<Widget>? actions,
  super.key,
}) extends StatelessWidget implements PreferredSizeWidget {
  /// {@macro studio_title_bar}
  this;

  @override
  Size get preferredSize => const Size.fromHeight(kYaruTitleBarHeight);

  @override
  Widget build(BuildContext context) {
    final canLeave = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final theme = Theme.of(context);
    // Yaru hides its window buttons on macOS, leaving them to the system,
    // whose title bar the app hides. Telling Yaru it runs elsewhere keeps
    // the buttons.
    return Theme(
      data: theme.platform == TargetPlatform.macOS
          ? theme.copyWith(platform: TargetPlatform.linux)
          : theme,
      child: YaruWindowTitleBar(
        leading: canLeave ? const Center(child: YaruBackButton()) : null,
        title: title,
        actions: actions,
        // Pages don't animate their title bars between them.
        heroTag: null,
      ),
    );
  }
}
