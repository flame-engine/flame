import 'package:flame/effects.dart';

/// Effect controller that wraps a [child] effect controller and repeats it
/// infinitely.
class InfiniteEffectController(final EffectController _child)
    extends EffectController
    with HasSingleChildEffectController {
  this : super.empty();

  @override
  EffectController get child => _child;

  @override
  bool get completed => false;

  @override
  double? get duration => double.infinity;

  @override
  double get progress => child.progress;

  @override
  bool get isRandom => child.isRandom;

  /// Advances the [child] controller, restarting it every time it completes.
  ///
  /// If a whole iteration of the [child] consumes no time (for example because
  /// its duration is zero) then repeating it would never use up [dt], so the
  /// remaining time is dropped instead of looping forever.
  @override
  double advance(double dt) {
    var t = child.advance(dt);
    while (t > 0) {
      child.setToStart();
      final remaining = child.advance(t);
      if (remaining == t) {
        break;
      }
      t = remaining;
    }
    return 0;
  }

  /// Same as [advance], but going backward in time.
  @override
  double recede(double dt) {
    var t = child.recede(dt);
    while (t > 0) {
      child.setToEnd();
      final remaining = child.recede(t);
      if (remaining == t) {
        break;
      }
      t = remaining;
    }
    return 0;
  }
}
