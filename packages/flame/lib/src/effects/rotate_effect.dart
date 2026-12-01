import 'package:flame/components.dart';
import 'package:flame/extensions.dart';
import 'package:flame/src/effects/controllers/effect_controller.dart';
import 'package:flame/src/effects/effect.dart';
import 'package:flame/src/effects/effect_target.dart';
import 'package:flame/src/effects/measurable_effect.dart';
import 'package:flame/src/effects/provider_interfaces.dart';

/// Rotate a component around its anchor.
///
/// Two constructors are provided:
///   - [RotateEffect.by] will rotate the target by the specified `angle`
///     relative to its orientation at the onset of the effect. For example,
///     rotating by `angle = tau/4` will turn the component 90° clockwise
///     relative to its initial direction;
///   - [RotateEffect.to] will rotate the target to the fixed orientation
///     specified by the `angle`. For example, rotating to `angle = tau/4` will
///     turn the component to look East regardless of its initial bearing. The
///     target turns in whichever direction is shorter, so it never turns by
///     more than half a circle.
///
/// This effect applies incremental changes to the component's angle, and
/// requires that any other effect or update logic applied to the same component
/// also used incremental updates.
class RotateEffect.by(
  /// The magnitude of the effect: how much the target should turn as the
  /// progress goes from 0 to 1.
  var double _angle,
  super.controller, {
  super.onComplete,
  super.key,
}) extends Effect with EffectTarget<AngleProvider> implements MeasurableEffect {
  factory RotateEffect.to(
    double angle,
    EffectController controller, {
    void Function()? onComplete,
    ComponentKey? key,
  }) {
    return _RotateToEffect(
      angle,
      controller,
      onComplete: onComplete,
      key: key,
    );
  }

  @override
  void apply(double progress) {
    final dProgress = progress - previousProgress;
    target.angle += _angle * dProgress;
  }

  @override
  double measure() => _angle.abs();
}

class _RotateToEffect(
  double angle,
  EffectController controller, {
  super.onComplete,
  super.key,
}) extends RotateEffect {
  this : super.by(0, controller);

  final double _destinationAngle = angle;

  @override
  void onStart() {
    _angle = (_destinationAngle - target.angle).toNormalizedAngle();
  }
}
