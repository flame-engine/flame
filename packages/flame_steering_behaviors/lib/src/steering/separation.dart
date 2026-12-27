import 'package:flame/components.dart';
import 'package:flame_steering_behaviors/flame_steering_behaviors.dart';

/// {@template separation}
/// Separation steering algorithm.
///
/// Steers away from each of the [entities] that is closer than [maxDistance].
/// The closer an entity is, the stronger the acceleration away from it, up to
/// [maxAcceleration].
/// {@endtemplate}
class const Separation(
  /// The entities to separate from.
  final Iterable<PositionComponent> entities, {

  /// The maximum distance at which the entity will separate.
  required final double maxDistance,

  /// The maximum acceleration the entity can apply to enable separation.
  required final double maxAcceleration,
}) extends SteeringCore {
  @override
  Vector2 getSteering(Steerable parent) {
    final acceleration = Vector2.zero();
    for (final entity in entities) {
      if (entity == parent) {
        continue;
      }
      final direction = parent.position - entity.position;
      final dist = direction.length;
      if (dist < maxDistance) {
        final strength = maxAcceleration * (1 - dist / maxDistance);

        direction.normalize();
        acceleration.add(direction * strength);
      }
    }
    return acceleration;
  }
}
