import 'dart:math';

import 'package:flame/src/effects/controllers/effect_controller.dart';
import 'package:flame/src/effects/effect.dart';

class CombinedEffectController(
  final List<Effect> effects, {
  required final bool alternate,
}) extends EffectController {
  this : super.empty();

  final double _duration = _calculateDuration(effects, alternate);

  double t = 0;

  static double _calculateDuration(List<Effect> effects, bool alternate) {
    var duration = 0.0;
    for (final effect in effects) {
      duration = max(duration, effect.controller.duration ?? 0);
    }
    if (alternate) {
      duration *= 2;
    }
    return duration;
  }

  @override
  double? get duration => _duration;

  @override
  double get progress =>
      alternate ? (_duration - t) / _duration : t / _duration;

  @override
  bool get completed => t >= _duration;

  @override
  double advance(double dt) {
    if (completed) {
      return dt;
    }
    final t0 = t;
    t += dt;

    if (alternate && t > _duration / 2 && t0 <= _duration / 2) {
      // Transition from forward to backward
      final tInForward = _duration / 2 - t0;
      final tInBackward = t - _duration / 2;
      for (final effect in effects) {
        effect.advance(tInForward);
        if (tInBackward > 0) {
          effect.recede(tInBackward);
        }
      }
    } else if (!alternate || t <= _duration / 2) {
      // Forward
      for (final effect in effects) {
        final effectDuration = effect.controller.duration ?? 0;
        if (t0 < effectDuration) {
          final t1 = min(t, effectDuration);
          effect.advance(t1 - t0);
        }
      }
    } else {
      // Backward
      for (final effect in effects) {
        final effectDuration = effect.controller.duration ?? 0;
        final timeInAlt = t0 - _duration / 2;
        if (timeInAlt < effectDuration) {
          final t1 = min(t - _duration / 2, effectDuration);
          effect.recede(t1 - timeInAlt);
        }
      }
    }

    if (t >= _duration) {
      final surplus = t - _duration;
      t = _duration;
      return surplus;
    }
    return 0;
  }

  @override
  double recede(double dt) {
    if (t <= 0) {
      return dt;
    }
    final t0 = t;
    t -= dt;
    final t1 = max(t, 0.0);

    final halfDuration = _duration / 2;
    if (alternate && t0 > halfDuration && t1 < halfDuration) {
      // Transition from backward to forward
      _moveEffects(t0, halfDuration);
      _moveEffects(halfDuration, t1);
    } else {
      _moveEffects(t0, t1);
    }

    if (t <= 0) {
      final surplus = -t;
      t = 0;
      return surplus;
    }
    return 0;
  }

  /// Moves each effect from where it is at time [from] of this controller to
  /// where it is at time [to]. Both times have to be in the same half when
  /// [alternate] is true.
  void _moveEffects(double from, double to) {
    for (final effect in effects) {
      final effectDuration = effect.controller.duration ?? 0;
      final delta =
          _effectTime(to, effectDuration) - _effectTime(from, effectDuration);
      if (delta > 0) {
        effect.advance(delta);
      } else if (delta < 0) {
        effect.recede(-delta);
      }
    }
  }

  /// The time of an effect with the given [effectDuration] when this
  /// controller is at [time], matching how [advance] moves the effects.
  double _effectTime(double time, double effectDuration) {
    final halfDuration = _duration / 2;
    if (alternate && time > halfDuration) {
      return max(effectDuration - (time - halfDuration), 0.0);
    }
    return min(time, effectDuration);
  }

  @override
  void setToEnd() {
    t = _duration;
    for (final effect in effects) {
      if (alternate) {
        // An alternating combination ends with its effects back at the start.
        effect.reset();
      } else {
        effect.resetToEnd();
      }
    }
  }

  @override
  void setToStart() {
    t = 0;
    for (final effect in effects) {
      effect.reset();
    }
  }
}
