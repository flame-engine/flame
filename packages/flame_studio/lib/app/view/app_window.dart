import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';
import 'package:yaru/yaru.dart';

/// Prepares the app window before the app runs: hides the title bar of the
/// system, since every page draws its own Yaru title bar, with the window
/// buttons.
Future<void> initAppWindow() async {
  WidgetsFlutterBinding.ensureInitialized();
  await YaruWindowTitleBar.ensureInitialized();
  // Yaru keeps the macOS traffic lights, and draws no buttons of its own
  // there. The app draws the Yaru buttons on every platform, so the traffic
  // lights are hidden.
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
    await windowManager.setTitleBarStyle(
      TitleBarStyle.hidden,
      windowButtonVisibility: false,
    );
  }
}
