import 'dart:math' as math;

import 'package:flame/geometry.dart';
import 'package:flame/src/game/transform2d.dart';
import 'package:flame_test/flame_test.dart';
import 'package:test/test.dart';
import 'package:vector_math/vector_math.dart';

void main() {
  // Implementation of statistical error propagation based on
  // Tellinghuisen, J. (2001). Statistical Error Propagation.
  // https://pubs.acs.org/doi/10.1021/jp003484u
  // Note: this function is only applicable to the globalToLocal 2D transform
  // round trip.
  double transform2dRoundTripUncertainty(
    Transform2D transform,
    Vector2 point,
  ) {
    final m = transform.transformMatrix.storage;
    final det = m[0] * m[5] - m[1] * m[4];

    // Float32 machine epsilon: Vector2 and Matrix4 both use Float32List.
    const epsilon = 1 / (1 << 23);

    final matrixNorm = math.sqrt(
      m[0] * m[0] + m[1] * m[1] + m[4] * m[4] + m[5] * m[5],
    );

    final double invDetAbs;
    if (det.abs() > 1e-10) {
      invDetAbs = 1.0 / det.abs();
    } else {
      invDetAbs = 1e6;
    }

    // The dominant error is float32 rounding of the intermediate global
    // Vector2 produced by localToGlobal. A rounding error of ~epsilon*globalMag
    // is then amplified by the inverse transform's factor matrixNorm/|det|.
    // This bound uses the actual intermediate magnitude (not just the local
    // point), which matters when translation is large relative to scale.
    final globalX = m[0] * point.x + m[4] * point.y + m[12];
    final globalY = m[1] * point.x + m[5] * point.y + m[13];
    final globalMagnitude = math.max(globalX.abs(), globalY.abs());

    return 3 * epsilon * globalMagnitude * matrixNorm * invDetAbs + epsilon;
  }

  group('Transform2D', () {
    test('basic construction', () {
      final t = Transform2D()
        ..position = Vector2(3, 6)
        ..scale = Vector2(2, 0.5)
        ..angle = 1
        ..offset = Vector2(-1, -10);
      expect(t.position, Vector2(3, 6));
      expect(t.scale, Vector2(2, 0.5));
      expect(t.angle, 1);
      expect(t.offset, Vector2(-1, -10));
    });

    test('listenable .position', () {
      final t = Transform2D();
      var notified = 0;
      t.position.addListener(() {
        notified++;
      });

      final zero = Vector2.zero();
      expect(t.localToGlobal(zero), zero);

      t.position.setValues(5, 11);
      expect(t.position, Vector2(5, 11));
      expect(t.localToGlobal(zero), Vector2(5, 11));
      expect(notified, 1);

      t.x = 19;
      expect(t.position, Vector2(19, 11));
      expect(t.localToGlobal(zero), Vector2(19, 11));
      expect(notified, 2);

      t.y = 0;
      expect(t.position, Vector2(19, 0));
      expect(notified, 3);

      t.position.setFrom(Vector2(7, 2.2));
      expect(t.x, closeTo(7, toleranceFloat32(7)));
      expect(t.y, closeTo(2.2, toleranceFloat32(2.2)));
      expect(notified, 4);

      t.position.setZero();
      expect(t.position, zero);
      expect(t.localToGlobal(zero), zero);
      expect(notified, 5);
    });

    test('its own vectors tell it of a change without a listener', () {
      final t = Transform2D();
      // A world of static components holds thousands of transforms; a listener
      // list on each of their vectors is memory nothing else uses.
      // ignore: invalid_use_of_protected_member
      expect(t.position.hasListeners, isFalse);
      // ignore: invalid_use_of_protected_member
      expect(t.scale.hasListeners, isFalse);
      // ignore: invalid_use_of_protected_member
      expect(t.offset.hasListeners, isFalse);

      var notified = 0;
      t.addListener(() => notified++);
      t.position.x = 3;
      t.scale.setValues(2, 4);
      t.offset.setFrom(Vector2(1, -1));
      expect(notified, 3);
      expect(t.localToGlobal(Vector2.zero()), Vector2(5, -4));
    });

    test('a vector updates the transform before its own listeners run', () {
      final t = Transform2D();
      final seen = <String>[];
      t.addListener(() => seen.add('transform'));
      t.position.addListener(
        () => seen.add('position ${t.transformMatrix.storage[12]}'),
      );
      t.scale.addListener(
        () => seen.add('scale ${t.transformMatrix.storage[0]}'),
      );
      t.offset.addListener(
        () => seen.add('offset ${t.transformMatrix.storage[13]}'),
      );

      t.position.setValues(7, 0);
      t.scale.x = 2;
      t.offset.y = 5;
      expect(seen, [
        'transform',
        'position 7.0',
        'transform',
        'scale 2.0',
        'transform',
        'offset 5.0',
      ]);
    });

    test('batch updates notify the transform once', () {
      final t = Transform2D();
      var notified = 0;
      var positionNotified = 0;
      t.addListener(() => notified++);
      t.position.addListener(() => positionNotified++);
      t.setFrom(
        Transform2D()
          ..position = Vector2(1, 2)
          ..scale = Vector2(3, 4)
          ..offset = Vector2(5, 6),
      );
      expect(notified, 1);
      expect(positionNotified, 1);
      expect(t.localToGlobal(Vector2.zero()), Vector2(16, 26));
    });

    test('listenable .scale', () {
      final t = Transform2D();
      var notified = 0;
      t.scale.addListener(() {
        notified++;
      });

      final one = Vector2.all(1);
      expect(t.localToGlobal(one), one);

      t.scale.setValues(2, 3);
      expect(t.scale, Vector2(2, 3));
      expect(t.localToGlobal(one), Vector2(2, 3));
      expect(notified, 1);

      t.scale.setFrom(Vector2(-1, 3));
      expect(t.localToGlobal(one), Vector2(-1, 3));
      expect(notified, 2);

      t.scale.multiply(Vector2.all(3));
      expect(t.scale, Vector2(-3, 9));
      expect(t.localToGlobal(one), Vector2(-3, 9));
      expect(notified, 3);
    });

    test('offset', () {
      final t = Transform2D();
      t.position = Vector2(5, 5);
      t.scale = Vector2(2, 10);
      t.offset = Vector2(1, 0);
      t.angleDegrees = 90;
      // offset of 1 in X direction becomes 2 units because of scale,
      // and changes into Y direction because of rotation:
      expect(t.localToGlobal(Vector2.zero()), Vector2(5, 7));
    });

    test('angle', () {
      final t = Transform2D();
      t.angle = tau / 6;
      expect(t.angleDegrees, closeTo(60, 1e-10));
      t.angleDegrees = 45;
      expect(t.angle, closeTo(tau / 8, 1e-10));
      t.angle = 1;
      expect(t.angle, 1);
      expect(t.angleDegrees, closeTo(360 / tau, 1e-10));
    });

    test('.closeTo', () {
      final t1 = Transform2D();
      final t2 = Transform2D()..angleDegrees = 359;
      expect(t1.closeTo(t2, tolerance: 0.02), true);
      expect(t1.closeTo(t2, tolerance: 0.01), false);
      t1.angle += 17.2855;
      t2.angle += 17.2857;
      expect(t1.closeTo(t2, tolerance: 0.02), true);
      expect(t1.closeTo(t2, tolerance: 0.01), false);
    });

    test('.copy', () {
      final t1 = Transform2D()
        ..position.setValues(3, 11)
        ..scale.setValues(2.4, 5.6)
        ..offset.setValues(-4, 19)
        ..angle = 4;
      final t2 = Transform2D.copy(t1);
      t1.position.setValues(4, 7);
      t1.scale.setValues(2, 0);
      t1.offset.setZero();
      t1.angle = -1;
      // Now check that t2 didn't change
      expect(t2.position, Vector2(3, 11));
      expect(t2.scale, Vector2(2.4, 5.6));
      expect(t2.offset, Vector2(-4, 19));
      expect(t2.angle, 4);
    });

    test('flips', () {
      final t = Transform2D();
      final one = Vector2.all(1);
      expect(t.localToGlobal(one), one);
      t.flipHorizontally();
      expect(t.localToGlobal(one), Vector2(-1, 1));
      t.flipVertically();
      expect(t.localToGlobal(one), Vector2(-1, -1));
      t.flipHorizontally();
      expect(t.localToGlobal(one), Vector2(1, -1));
      t.flipVertically();
      expect(t.localToGlobal(one), Vector2(1, 1));
    });

    testRandom('random', (math.Random rnd) {
      for (var i = 0; i < 20; i++) {
        final translation = Vector2(
          rnd.nextDouble() * 10,
          rnd.nextDouble() * 10,
        );
        final rotation = rnd.nextDouble() * 10;
        final scale = Vector2(
          (rnd.nextDouble() - 0.3) * 3,
          (rnd.nextDouble() - 0.2) * 3,
        );
        final offset = Vector2(
          (rnd.nextDouble() - 0.5) * 10,
          (rnd.nextDouble() - 0.5) * 10,
        );
        final transform2d = Transform2D()
          ..position = translation
          ..angle = rotation
          ..scale = scale
          ..offset = offset;
        final matrix4 = Matrix4.identity()
          ..translateByDouble(translation.x, translation.y, 0.0, 1.0)
          ..rotateZ(rotation)
          ..scaleByDouble(scale.x, scale.y, 1.0, 1.0)
          ..translateByDouble(offset.x, offset.y, 0.0, 1.0);

        for (var k = 0; k < 16; k++) {
          expect(
            transform2d.transformMatrix.storage[k],
            closeTo(
              matrix4.storage[k],
              toleranceVector2Float32(translation) +
                  toleranceFloat32(rotation) +
                  toleranceVector2Float32(scale) +
                  toleranceVector2Float32(offset),
            ),
          );
        }
        // Check round-trip conversion between local and global
        final point1 = Vector2(
          (rnd.nextDouble() - 0.5) * 5,
          (rnd.nextDouble() - 0.5) * 5,
        );
        final point2 = transform2d.globalToLocal(
          transform2d.localToGlobal(point1),
        );

        final tolerance = transform2dRoundTripUncertainty(transform2d, point1);
        expect(
          point1,
          closeToVector(
            point2,
            tolerance,
          ),
        );
      }
    });

    test('degenerate transform', () {
      final t = Transform2D();
      t.scale = Vector2(1, 0);
      final point = Vector2.all(1);
      expect(t.localToGlobal(point), Vector2(1, 0));
      expect(t.globalToLocal(point), Vector2(0, 0));

      t.angleDegrees = 60;
      expect(t.localToGlobal(point).x, closeTo(1 / 2, toleranceFloat32(1 / 2)));
      expect(
        t.localToGlobal(point).y,
        closeTo(math.sqrt(3) / 2, toleranceFloat32(math.sqrt(3) / 2)),
      );
      expect(t.globalToLocal(point), Vector2(0, 0));

      t.scale = Vector2(0, 1);
      expect(t.globalToLocal(point), Vector2(0, 0));
    });

    group('transformMatrix setter', () {
      test('setting transformMatrix updates properties', () {
        final transform = Transform2D();
        final matrix = Matrix4.identity()
          ..translateByDouble(10.0, 20.0, 0.0, 1.0)
          ..rotateZ(0.5)
          ..scaleByDouble(2.0, 3.0, 1.0, 1.0);

        transform.transformMatrix = matrix;

        expect(transform.position.x, closeTo(10.0, 1e-7));
        expect(transform.position.y, closeTo(20.0, 1e-7));
        expect(transform.angle, closeTo(0.5, 1e-7));
        expect(transform.scale.x, closeTo(2.0, 1e-7));
        expect(transform.scale.y, closeTo(3.0, 1e-7));
        expect(transform.offset.x, 0.0);
        expect(transform.offset.y, 0.0);
      });

      test('setting transformMatrix with offset', () {
        final transform = Transform2D();
        transform.offset = Vector2(5, 5);

        // Matrix that corresponds to:
        // translate(10, 20) -> rotateZ(0) -> scale(1, 1) -> translate(5, 5)
        // which is effectively translate(15, 25)
        final matrix = Matrix4.identity()
          ..translateByDouble(15.0, 25.0, 0.0, 1.0);

        transform.transformMatrix = matrix;

        // If we preserve offset(5, 5), then position should be (10, 20)
        expect(transform.offset, Vector2(5, 5));
        expect(transform.position.x, closeTo(10.0, 1e-7));
        expect(transform.position.y, closeTo(20.0, 1e-7));
        expect(transform.angle, closeTo(0.0, 1e-7));
        expect(transform.scale.x, closeTo(1.0, 1e-7));
        expect(transform.scale.y, closeTo(1.0, 1e-7));
      });

      test('setting transformMatrix triggers notification only once', () {
        final transform = Transform2D();
        var notifications = 0;
        transform.addListener(() => notifications++);

        transform.transformMatrix = Matrix4.identity()
          ..translateByDouble(10.0, 10.0, 0.0, 1.0);

        expect(notifications, 1);
      });
    });
  });
}
