import 'dart:math';

import 'package:meta/meta.dart';

/// When you don't care about what [Random] object you have and don't want to
/// create an unnecessary object you can use this pre-created object.
///
/// Everything in Flame that takes an optional [Random] uses this one when none
/// is given. It is seeded when a game that has the `HasRandomSeed` mixin is
/// given a seed from the Flame CLI.
final Random randomFallback = _fallback;

final _fallback = _SeedableRandom();

/// Makes [randomFallback] produce the sequence that belongs to [seed] from now
/// on, also for the objects that already hold on to it.
@internal
void seedRandomFallback(int seed) => _fallback._random = Random(seed);

class _SeedableRandom() implements Random {
  Random _random = Random();

  @override
  bool nextBool() => _random.nextBool();

  @override
  double nextDouble() => _random.nextDouble();

  @override
  int nextInt(int max) => _random.nextInt(max);
}
