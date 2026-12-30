import 'dart:convert';
import 'dart:developer';

import 'package:flame/game.dart';
import 'package:flame/src/devtools/dev_tools_connector.dart';
import 'package:flame/src/math/random_fallback.dart';

/// The [RandomSeedConnector] is responsible for seeding the games that opted in
/// to it with [HasRandomSeed].
class RandomSeedConnector() extends DevToolsConnector {
  @override
  void init() {
    // Seed the random numbers of the game and of Flame.
    registerGameExtension(
      'ext.flame_devtools.setRandomSeed',
      (game, parameters) async {
        final seed = int.tryParse(parameters['seed'] ?? '');
        if (seed == null) {
          return ServiceExtensionResponse.error(
            ServiceExtensionResponse.invalidParams,
            'The seed parameter has to be an integer.',
          );
        }
        if (game is! HasRandomSeed) {
          return ServiceExtensionResponse.error(
            ServiceExtensionResponse.invalidParams,
            'The game cannot be seeded, add the HasRandomSeed mixin to it.',
          );
        }
        seedRandomFallback(seed);
        await game.onRandomSeed(seed);
        // A paused game doesn't repaint by itself, so it is repainted here to
        // show what the game changed.
        if (game.isAttached) {
          game.renderBox.markNeedsPaint();
        }
        return ServiceExtensionResponse.result(json.encode({'seed': seed}));
      },
    );
  }
}
