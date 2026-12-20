import 'package:material_ui/material_ui.dart';
import 'package:yaru/yaru.dart';

/// The look of the Flame Studio: the Yaru theme, in its orange variant,
/// made denser and with always visible scrollbars, as desktop apps are.
abstract final class AppTheme() {
  /// Creates an [AppTheme].
  this;

  /// The Yaru settings of the app, given to `YaruTheme`.
  ///
  /// The variant is fixed, so the theme doesn't follow the accent color of
  /// the desktop on Linux, and looks the same on every platform.
  static const yaru = YaruThemeData(
    variant: YaruVariant.orange,
    visualDensity: VisualDensity.compact,
  );

  /// The theme used when the system is in light mode.
  static ThemeData get light => _desktop(yaru.theme);

  /// The theme used when the system is in dark mode.
  static ThemeData get dark => _desktop(yaru.darkTheme);

  static ThemeData _desktop(ThemeData theme) {
    return theme.copyWith(
      scrollbarTheme: theme.scrollbarTheme.copyWith(
        thumbVisibility: const WidgetStatePropertyAll(true),
      ),
    );
  }
}
