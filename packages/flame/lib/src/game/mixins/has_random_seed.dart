import 'dart:async';

import 'package:flame/src/game/flame_game.dart';

/// Lets a game be seeded from the outside while it runs in debug mode, with
/// `flame seed <seed>` from the Flame CLI, so that it plays out the same way
/// every time.
///
/// ```dart
/// class MyGame extends FlameGame with HasRandomSeed {
///   Random random = Random();
///
///   @override
///   Future<void> onLoad() => startLevel();
///
///   @override
///   Future<void> onRandomSeed(int seed) {
///     random = Random(seed);
///     return startLevel();
///   }
///
///   Future<void> startLevel() {
///     world = MazeWorld(random: random);
///     return world.loaded;
///   }
/// }
/// ```
mixin HasRandomSeed on FlameGame {
  /// Called when the game is given a [seed].
  ///
  /// Replace every `Random` that the game uses with one that is created from
  /// the [seed]. The `randomFallback`, which Flame uses where it isn't given a
  /// `Random`, has already been seeded when this is called.
  ///
  /// What the game did with random numbers before this call is not undone, so
  /// start the level over here if it depends on them.
  ///
  /// The command waits for the returned future. The game can be paused at that
  /// point, so don't wait for something that needs the game loop, such as
  /// `Component.mounted`.
  FutureOr<void> onRandomSeed(int seed);
}
