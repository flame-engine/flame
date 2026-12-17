import 'package:flame/extensions.dart';
import 'package:flame_steering_behaviors/flame_steering_behaviors.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/helpers.dart';

void main() {
  group('Pursue', () {
    test('calculates the pursue-ing acceleration', () {
      final parent = SteerableEntity(position: Vector2.all(50));
      final target = SteerableEntity(position: Vector2.zero());

      final pursue = Pursue(
        target,
        maxPrediction: 0.1,
      );

      final steering = pursue.getSteering(parent);

      expect(steering, closeToVector(Vector2(-70.71, -70.71), 0.01));
    });

    test('leads a moving target when the prediction is bound by speed', () {
      final parent = SteerableEntity(position: Vector2.zero())
        ..velocity.setValues(0, 20);
      final target = SteerableEntity(position: Vector2(0, 30))
        ..velocity.setValues(10, 0);

      final pursue = Pursue(
        target,
        maxPrediction: 5,
      );

      // distance / speed = 30 / 20 = 1.5 is below maxPrediction (5), so the
      // prediction is bound by speed. The target moves along +x, so its
      // predicted position is (0, 30) + (10, 0) * 1.5 = (15, 30) and the
      // steering leads it toward +x. Reading the parent's velocity instead
      // of the target's would aim at (0, 100).
      final steering = pursue.getSteering(parent);

      expect(steering, closeToVector(Vector2(44.72, 89.44), 0.01));
    });

    test('leads a moving target along the target velocity', () {
      final parent = SteerableEntity(position: Vector2.zero());
      final target = SteerableEntity(position: Vector2(0, 30))
        ..velocity.setValues(10, 0);

      final pursue = Pursue(
        target,
        maxPrediction: 5,
      );

      // The parent is at rest, so the prediction is clamped to
      // maxPrediction (5). The target moves along +x, so its predicted
      // position is (0, 30) + (10, 0) * 5 = (50, 30). The steering therefore
      // leads the target toward +x instead of pointing straight at its
      // current position of (0, 30).
      final steering = pursue.getSteering(parent);

      expect(steering, closeToVector(Vector2(85.75, 51.45), 0.01));
    });
  });
}
