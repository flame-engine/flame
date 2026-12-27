import 'dart:convert';
import 'dart:developer';

import 'package:flame/src/devtools/dev_tools_connector.dart';

/// The [ComponentCountConnector] is responsible for reporting the component
/// count of the game to the devtools extension.
class ComponentCountConnector() extends DevToolsConnector {
  @override
  void init() {
    // Get the amount of components in the tree.
    registerGameExtension(
      'ext.flame_devtools.getComponentCount',
      (game, parameters) async {
        var componentCount = 0;
        game.propagateToChildren((_) {
          componentCount++;
          return true;
        });

        return ServiceExtensionResponse.result(
          json.encode({
            'component_count': componentCount,
          }),
        );
      },
    );
  }
}
