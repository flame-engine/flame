import 'package:flame/game.dart';
import 'package:flame_navigation_example/control_panel.dart';
import 'package:flame_navigation_example/navigation_example.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: GameWidget<NavigationExample>(
        game: NavigationExample(),
        overlayBuilderMap: {
          NavigationExample.panelOverlay: (context, game) =>
              ControlPanel(world: game.world),
        },
      ),
    ),
  );
}
