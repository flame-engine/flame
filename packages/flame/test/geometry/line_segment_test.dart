import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/geometry.dart';
import 'package:test/test.dart';

void main() {
  group('LineSegment', () {
    test('midpoint', () {
      final lineSegment1 = LineSegment(Vector2.zero(), Vector2.all(2));
      expect(lineSegment1.midpoint, Vector2.all(1));

      final lineSegment2 = LineSegment(Vector2.all(0), Vector2(0, 2));
      expect(lineSegment2.midpoint, Vector2(0, 1));
    });

    test('(to, from) and (direction, length) are equivalent', () {
      final lineSegment1 = LineSegment(Vector2(1, 1), Vector2(2, 1));
      expect(lineSegment1.from, Vector2(1, 1));
      expect(lineSegment1.to, Vector2(2, 1));

      expect(lineSegment1.length, 1);
      expect(lineSegment1.direction, Vector2(1, 0));

      final lineSegment2 = LineSegment.withLength(
        start: Vector2(1, 1),
        direction: Vector2(1, 0),
        length: 1,
      );
      expect(lineSegment2.from, Vector2(1, 1));
      expect(lineSegment2.to, Vector2(2, 1));

      expect(lineSegment2.length, 1);
      expect(lineSegment2.direction, Vector2(1, 0));
    });

    test('translate line segment', () {
      final line = LineSegment(Vector2.all(1), Vector2.all(2));

      final lineUp = line.translate(Vector2(0, -1));
      expect(lineUp.from, Vector2(1, 0));
      expect(lineUp.to, Vector2(2, 1));

      final lineDown = line.translate(Vector2(0, 1));
      expect(lineDown.from, Vector2(1, 2));
      expect(lineDown.to, Vector2(2, 3));

      final lineLeft = line.translate(Vector2(-1, 0));
      expect(lineLeft.from, Vector2(0, 1));
      expect(lineLeft.to, Vector2(1, 2));

      final lineRight = line.translate(Vector2(1, 0));
      expect(lineRight.from, Vector2(2, 1));
      expect(lineRight.to, Vector2(3, 2));

      final lineDiagonal = line.translate(Vector2(1, -1));
      expect(lineDiagonal.from, Vector2(2, 0));
      expect(lineDiagonal.to, Vector2(3, 1));
    });

    test('inflate and deflate', () {
      final line = LineSegment(Vector2(1, 2), Vector2(3, 2));

      final inflatedLine = line.inflate(1);
      expect(inflatedLine.from, Vector2(0, 2));
      expect(inflatedLine.to, Vector2(4, 2));

      final deflatedLine = line.deflate(0.5);
      expect(deflatedLine.from, Vector2(1.5, 2));
      expect(deflatedLine.to, Vector2(2.5, 2));
    });

    test('spread', () {
      final line = LineSegment(Vector2(0, 0), Vector2(10, 0));

      final points1 = line.spread(4);
      expect(points1.length, 4);
      expect(points1[0], Vector2(2, 0));
      expect(points1[1], Vector2(4, 0));
      expect(points1[2], Vector2(6, 0));
      expect(points1[3], Vector2(8, 0));

      final points2 = line.spread(0);
      expect(points2.length, 0);

      // expect an exception with message for negative amount
      expect(
        () => line.spread(-1),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            'Amount must be non-negative',
          ),
        ),
      );
    });

    test('Slightly angled line segments should intersect', () {
      // This tests that the epsilon is sufficiently large, see #3587
      final lineA = LineSegment(Vector2(-27.5, 2.5), Vector2(-22.5, 2.5));
      final lineB = LineSegment(Vector2(-25, -25), Vector2(-25 + 1 / 18, 25));
      expect(lineA.intersections(lineB), isNotEmpty);
    });

    test('Long line segments far from the origin should intersect', () {
      // With 32-bit vectors the intersection point is rounded to about 1e-4
      // here, which is more than the old tolerance allowed for segments this
      // long.
      final lineA = LineSegment(
        Vector2(-11.9935302734375, 644.5660400390625),
        Vector2(213.4909210205078, 1324.4595947265625),
      );
      final lineB = LineSegment(
        Vector2(333.929931640625, 876.9893188476562),
        Vector2(-132.43252563476562, 1092.0362548828125),
      );
      expect(lineA.intersections(lineB), hasLength(1));
      expect(lineB.intersections(lineA), hasLength(1));
    });

    test('Crossing segments intersect at any length and position', () {
      final random = Random(1);
      for (final scale in [10.0, 1000.0, 5000.0]) {
        for (var i = 0; i < 500; i++) {
          // two segments that cross at `center`, at least 0.2 rad apart
          final center = Vector2(
            random.nextDouble() * scale,
            random.nextDouble() * scale,
          );
          final angleA = random.nextDouble() * pi;
          final angleB = angleA + 0.2 + random.nextDouble() * (pi - 0.4);
          final lineA = LineSegment.withLength(
            start: center - Vector2(cos(angleA), sin(angleA)) * scale / 4,
            direction: Vector2(cos(angleA), sin(angleA)),
            length: scale / 2,
          );
          final lineB = LineSegment.withLength(
            start: center - Vector2(cos(angleB), sin(angleB)) * scale / 4,
            direction: Vector2(cos(angleB), sin(angleB)),
            length: scale / 2,
          );
          expect(
            lineA.intersections(lineB),
            hasLength(1),
            reason: '$lineA and $lineB cross',
          );
        }
      }
    });

    test('Segments that meet at an end point intersect', () {
      final random = Random(2);
      for (final scale in [10.0, 1000.0, 5000.0]) {
        for (var i = 0; i < 500; i++) {
          // lineA ends at `point`, where lineB crosses it
          final point = Vector2(
            random.nextDouble() * scale,
            random.nextDouble() * scale,
          );
          final angleA = random.nextDouble() * pi;
          final angleB = angleA + 0.2 + random.nextDouble() * (pi - 0.4);
          final directionB = Vector2(cos(angleB), sin(angleB));
          final lineA = LineSegment(
            point - Vector2(cos(angleA), sin(angleA)) * scale / 4,
            point.clone(),
          );
          final lineB = LineSegment(
            point - directionB * scale / 4,
            point + directionB * scale / 4,
          );
          expect(
            lineA.intersections(lineB),
            hasLength(1),
            reason: '$lineA and $lineB meet',
          );
        }
      }
    });

    group('containsPoint', () {
      final segment = LineSegment(Vector2(0, 0), Vector2(1000, 0));

      test('accepts points within epsilon of the segment', () {
        expect(segment.containsPoint(Vector2(500, 0)), isTrue);
        expect(segment.containsPoint(Vector2(500, 0.009)), isTrue);
        expect(segment.containsPoint(Vector2(-0.009, 0)), isTrue);
        expect(segment.containsPoint(Vector2(1000.009, 0)), isTrue);
      });

      test('rejects points further than epsilon from the segment', () {
        expect(segment.containsPoint(Vector2(500, 0.011)), isFalse);
        expect(segment.containsPoint(Vector2(-0.011, 0)), isFalse);
        expect(segment.containsPoint(Vector2(1000.011, 0)), isFalse);
        expect(
          segment.containsPoint(Vector2(500, 0.5), epsilon: 0.1),
          isFalse,
        );
        expect(
          segment.containsPoint(Vector2(500, 0.5), epsilon: 1),
          isTrue,
        );
      });

      test('a zero length segment only contains its own point', () {
        final point = LineSegment(Vector2(5, 5), Vector2(5, 5));
        expect(point.containsPoint(Vector2(5, 5)), isTrue);
        expect(point.containsPoint(Vector2(5.005, 5)), isTrue);
        expect(point.containsPoint(Vector2(100, 100)), isFalse);
      });
    });

    group('circleIntersections', () {
      test('secant segment crosses the circle twice', () {
        final segment = LineSegment(Vector2(0, 4), Vector2(6, 4));
        expect(
          segment.circleIntersections(Vector2(3, 4), 2),
          unorderedEquals([Vector2(1, 4), Vector2(5, 4)]),
        );
      });

      test('segment that ends inside of the circle crosses it once', () {
        final segment = LineSegment(Vector2(0, 4), Vector2(3, 4));
        expect(
          segment.circleIntersections(Vector2(3, 4), 2),
          [Vector2(1, 4)],
        );
      });

      test('tangent segment gives the point where it touches twice', () {
        final segment = LineSegment(Vector2(-5, 2), Vector2(5, 2));
        expect(
          segment.circleIntersections(Vector2.zero(), 2),
          [Vector2(0, 2), Vector2(0, 2)],
        );
      });

      test('segment inside of the circle has no intersections', () {
        final segment = LineSegment(Vector2(-1, 0), Vector2(1, 0));
        expect(segment.circleIntersections(Vector2.zero(), 2), isEmpty);
      });

      test('segment outside of the circle has no intersections', () {
        final center = Vector2.zero();
        expect(
          LineSegment(
            Vector2(5, -5),
            Vector2(5, 5),
          ).circleIntersections(center, 1),
          isEmpty,
        );
        expect(
          LineSegment(
            Vector2(2, 0),
            Vector2(5, 0),
          ).circleIntersections(center, 1),
          isEmpty,
        );
      });

      test('start of the segment on the edge of the circle is not counted', () {
        final segment = LineSegment(Vector2(2, 0), Vector2(5, 0));
        expect(segment.circleIntersections(Vector2.zero(), 2), isEmpty);
      });
    });
  });
}
