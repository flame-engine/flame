import 'dart:math';

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame/geometry.dart' as geometry;
import 'package:flame/geometry.dart';
import 'package:flame_test/flame_test.dart';
import 'package:test/test.dart';

import 'collision_test_helpers.dart';

void main() {
  group('LineSegment.isPointOnSegment', () {
    test('can catch simple point', () {
      final segment = LineSegment(
        Vector2.all(0),
        Vector2.all(1),
      );
      final point = Vector2.all(0.5);
      expect(
        segment.containsPoint(point),
        true,
        reason: 'Point should be on segment',
      );
    });

    test('should not catch point outside of segment, but on line', () {
      final segment = LineSegment(
        Vector2.all(0),
        Vector2.all(1),
      );
      final point = Vector2.all(3);
      expect(
        segment.containsPoint(point),
        false,
        reason: 'Point should not be on segment',
      );
    });

    test('should not catch point outside of segment', () {
      final segment = LineSegment(
        Vector2.all(0),
        Vector2.all(1),
      );
      final point = Vector2(3, 2);
      expect(
        segment.containsPoint(point),
        false,
        reason: 'Point should not be on segment',
      );
    });

    test('point on end of segment', () {
      final segment = LineSegment(
        Vector2.all(0),
        Vector2.all(1),
      );
      final point = Vector2.all(1);
      expect(
        segment.containsPoint(point),
        true,
        reason: 'Point should be on segment',
      );
    });

    test('point on beginning of segment', () {
      final segment = LineSegment(
        Vector2.all(0),
        Vector2.all(1),
      );
      final point = Vector2.all(0);
      expect(
        segment.containsPoint(point),
        true,
        reason: 'Point should be on segment',
      );
    });
  });

  group('LineSegment.intersections', () {
    test('simple intersection', () {
      final segmentA = LineSegment(Vector2.all(0), Vector2.all(1));
      final segmentB = LineSegment(Vector2(0, 1), Vector2(1, 0));
      final intersection = segmentA.intersections(segmentB);
      expect(
        intersection.isNotEmpty,
        true,
        reason: 'Should have intersection at (0.5, 0.5)',
      );
      expect(intersection.first == Vector2.all(0.5), true);
    });

    test('no intersection', () {
      final segmentA = LineSegment(Vector2.all(0), Vector2.all(1));
      final segmentB = LineSegment(Vector2(0, 1), Vector2(1, 2));
      final intersection = segmentA.intersections(segmentB);
      expect(
        intersection.isEmpty,
        true,
        reason: 'Should not have any intersection',
      );
    });

    test('same line segments', () {
      final segmentA = LineSegment(Vector2.all(0), Vector2.all(1));
      final segmentB = LineSegment(Vector2.all(0), Vector2.all(1));
      final intersection = segmentA.intersections(segmentB);
      expect(
        intersection,
        unorderedEquals([Vector2.all(0), Vector2.all(1)]),
        reason: 'Should intersect at the end points of the overlap',
      );
    });

    test('overlapping line segments', () {
      final segmentA = LineSegment(Vector2.all(0), Vector2.all(1));
      final segmentB = LineSegment(Vector2.all(0.5), Vector2.all(1.5));
      final intersection = segmentA.intersections(segmentB);
      expect(
        intersection,
        unorderedEquals([Vector2.all(0.5), Vector2.all(1)]),
        reason: 'Should intersect at the end points of the overlap',
      );
    });

    test('one pixel overlap in different angles', () {
      final segmentA = LineSegment(Vector2.all(0), Vector2.all(1));
      final segmentB = LineSegment(Vector2.all(0), Vector2(1, -1));
      final intersection = segmentA.intersections(segmentB);
      expect(
        intersection.isNotEmpty,
        true,
        reason: 'Should have intersection at (0, 0)',
      );
      expect(intersection.first == Vector2.all(0), true);
    });

    test('one pixel parallel overlap in same angle', () {
      final segmentA = LineSegment(Vector2.all(0), Vector2.all(1));
      final segmentB = LineSegment(Vector2.all(1), Vector2.all(2));
      final intersection = segmentA.intersections(segmentB);
      expect(
        intersection.isNotEmpty,
        true,
        reason: 'Should have intersection at (1, 1)',
      );
      expect(intersection.first == Vector2.all(1), true);
    });

    test('crossing lines whose segments are far apart', () {
      final segmentA = LineSegment(Vector2(0, 0), Vector2(1, 1));
      final segmentB = LineSegment(Vector2(10, 0), Vector2(11, -1));
      expect(
        segmentA.intersections(segmentB),
        isEmpty,
        reason: 'The lines cross at (5, 5) but neither segment reaches it',
      );
      expect(segmentB.intersections(segmentA), isEmpty);
    });

    test('segments meeting in a point at a right angle', () {
      final segmentA = LineSegment(Vector2(0, 0), Vector2(2, 0));
      final segmentB = LineSegment(Vector2(1, 0), Vector2(1, 3));
      expect(segmentA.intersections(segmentB), [Vector2(1, 0)]);
      expect(segmentB.intersections(segmentA), [Vector2(1, 0)]);
    });

    test('vertical and horizontal segments that miss by a gap', () {
      final segmentA = LineSegment(Vector2(0, 0), Vector2(2, 0));
      final segmentB = LineSegment(Vector2(1, 0.5), Vector2(1, 3));
      expect(segmentA.intersections(segmentB), isEmpty);
      expect(segmentB.intersections(segmentA), isEmpty);
    });
  });

  group('Line.intersections', () {
    test('simple line intersection', () {
      const line1 = Line(1, -1, 0);
      const line2 = Line(1, 1, 0);
      final intersection = line1.intersections(line2);
      expect(intersection.isNotEmpty, true, reason: 'Should have intersection');
      expect(intersection.first == Vector2.all(0), true);
    });

    test('lines with c value', () {
      const line1 = Line(1, 1, 1);
      const line2 = Line(1, -1, 1);
      final intersection = line1.intersections(line2);
      expect(intersection.isNotEmpty, true, reason: 'Should have intersection');
      expect(intersection.first == Vector2(1, 0), true);
    });

    test('does not catch parallel lines', () {
      const line1 = Line(1, 1, -3);
      const line2 = Line(1, 1, 6);
      final intersection = line1.intersections(line2);
      expect(
        intersection.isEmpty,
        true,
        reason: 'Should not have intersection',
      );
    });

    test('does not catch same line', () {
      const line1 = Line(1, 1, 1);
      const line2 = Line(1, 1, 1);
      final intersection = line1.intersections(line2);
      expect(
        intersection.isEmpty,
        true,
        reason: 'Should not have intersection',
      );
    });
  });

  group('LinearEquation.fromPoints', () {
    test('simple line from points', () {
      final line = Line.fromPoints(Vector2.zero(), Vector2.all(1));
      expect(line.a == 1.0, true, reason: 'a value is not correct');
      expect(line.b == -1.0, true, reason: 'b value is not correct');
      expect(line.c == 0.0, true, reason: 'c value is not correct');
    });

    test('line not going through origin', () {
      final line = Line.fromPoints(Vector2(-2, 0), Vector2(0, 2));
      expect(line.a == 2.0, true, reason: 'a value is not correct');
      expect(line.b == -2.0, true, reason: 'b value is not correct');
      expect(line.c == -4.0, true, reason: 'c value is not correct');
    });

    test('straight vertical line', () {
      final line = Line.fromPoints(Vector2.all(1), Vector2(1, -1));
      expect(line.a == -2.0, true, reason: 'a value is not correct');
      expect(line.b == 0.0, true, reason: 'b value is not correct');
      expect(line.c == -2.0, true, reason: 'c value is not correct');
    });

    test('straight horizontal line', () {
      final line = Line.fromPoints(Vector2.all(1), Vector2(2, 1));
      expect(line.a == 0.0, true, reason: 'a value is not correct');
      expect(line.b == -1.0, true, reason: 'b value is not correct');
      expect(line.c == -1.0, true, reason: 'c value is not correct');
    });
  });

  group('LineSegment.pointsAt', () {
    test('simple pointing', () {
      final segment = LineSegment(Vector2.zero(), Vector2.all(1));
      const line = Line(1, 1, 3);
      final isPointingAt = segment.pointsAt(line);
      expect(isPointingAt, true, reason: 'Line should be pointed at');
    });

    test('is not pointed at when crossed', () {
      final segment = LineSegment(Vector2.zero(), Vector2.all(3));
      const line = Line(1, 1, 3);
      final isPointingAt = segment.pointsAt(line);
      expect(isPointingAt, false, reason: 'Line should not be pointed at');
    });

    test('is not pointed at when parallel', () {
      final segment = LineSegment(Vector2.zero(), Vector2(1, -1));
      const line = Line(1, 1, 3);
      final isPointingAt = segment.pointsAt(line);
      expect(isPointingAt, false, reason: 'Line should not be pointed at');
    });

    test('horizontal line can be pointed at', () {
      final segment = LineSegment(Vector2.zero(), Vector2.all(1));
      const line = Line(0, 1, 2);
      final isPointingAt = segment.pointsAt(line);
      expect(isPointingAt, true, reason: 'Line should be pointed at');
    });

    test('vertical line can be pointed at', () {
      final segment = LineSegment(Vector2.zero(), Vector2.all(1));
      const line = Line(1, 0, 2);
      final isPointingAt = segment.pointsAt(line);
      expect(isPointingAt, true, reason: 'Line should be pointed at');
    });
  });

  group('Polygon intersections tests', () {
    test('simple polygon collision', () {
      final polygonA = PolygonComponent(
        [
          Vector2(2, 2),
          Vector2(3, 1),
          Vector2(2, 0),
          Vector2(1, 1),
        ],
      );
      final polygonB = PolygonComponent(
        [
          Vector2(1, 2),
          Vector2(2, 1),
          Vector2(1, 0),
          Vector2(0, 1),
        ],
      );
      final intersections = geometry.intersections(polygonA, polygonB);
      expect(
        intersections.contains(Vector2(1.5, 0.5)),
        true,
        reason: 'Missed one intersection',
      );
      expect(
        intersections.contains(Vector2(1.5, 1.5)),
        true,
        reason: 'Missed one intersection',
      );
      expect(
        intersections.length == 2,
        true,
        reason: 'Wrong number of intersections',
      );
    });

    test('collision on shared line segment', () {
      final polygonA = PolygonComponent([
        Vector2(1, 1),
        Vector2(1, 2),
        Vector2(2, 2),
        Vector2(2, 1),
      ]);
      final polygonB = PolygonComponent([
        Vector2(2, 1),
        Vector2(2, 2),
        Vector2(3, 2),
        Vector2(3, 1),
      ]);
      final intersections = geometry.intersections(polygonA, polygonB);
      expect(
        intersections,
        containsAll([
          Vector2(2.0, 2.0),
          Vector2(2.0, 1.0),
        ]),
        reason: 'Does not have all the correct intersection points',
      );
      expect(
        intersections.length == 2,
        true,
        reason: 'Wrong number of intersections',
      );
    });

    test('one point collision', () {
      final polygonA = PolygonComponent([
        Vector2(1, 1),
        Vector2(1, 2),
        Vector2(2, 2),
        Vector2(2, 1),
      ]);
      final polygonB = PolygonComponent([
        Vector2(2, 2),
        Vector2(2, 3),
        Vector2(3, 3),
        Vector2(3, 2),
      ]);
      final intersections = geometry.intersections(polygonA, polygonB);
      expect(
        intersections.contains(Vector2(2.0, 2.0)),
        true,
        reason: 'Does not have all the correct intersection points',
      );
      expect(
        intersections.length == 1,
        true,
        reason: 'Wrong number of intersections',
      );
    });

    test('collision while no corners are inside the other body', () {
      final polygonA = PolygonComponent.relative(
        [
          Vector2(1, 1),
          Vector2(1, -1),
          Vector2(-1, -1),
          Vector2(-1, 1),
        ],
        position: Vector2.zero(),
        parentSize: Vector2(2, 4),
      );
      final polygonB = PolygonComponent.relative(
        [
          Vector2(1, 1),
          Vector2(1, -1),
          Vector2(-1, -1),
          Vector2(-1, 1),
        ],
        position: Vector2.zero(),
        parentSize: Vector2(4, 2),
      );
      final intersections = geometry.intersections(polygonA, polygonB);
      expect(
        intersections,
        containsAll([
          Vector2(2, 0),
          Vector2(2, 2),
          Vector2(0, 0),
          Vector2(0, 2),
        ]),
        reason: 'Does not have all the correct intersection points',
      );
      expect(
        intersections.length == 4,
        true,
        reason: 'Wrong number of intersections',
      );
    });

    test('collision with advanced hitboxes in different quadrants', () {
      final polygonA = PolygonComponent([
        Vector2(0, 0),
        Vector2(-1, 1),
        Vector2(0, 3),
        Vector2(2, 2),
        Vector2(1.5, 0.5),
      ]);
      final polygonB = PolygonComponent([
        Vector2(-2, -2),
        Vector2(-3, 0),
        Vector2(-2, 3),
        Vector2(1, 2),
        Vector2(2, 1),
      ]);
      final intersections = geometry.intersections(polygonA, polygonB);
      expect(
        intersections,
        containsAll([
          Vector2(-0.2857142857142857, 2.4285714285714284),
          Vector2(1.7500000000000002, 1.2500000000000002),
          Vector2(1.5555555555555556, 0.6666666666666667),
          Vector2(1.1999999999999997, 0.39999999999999997),
        ]),
        reason: 'Does not have all the correct intersection points',
      );
      expect(
        intersections.length == 4,
        true,
        reason: 'Wrong number of intersections',
      );
    });

    test('Rectangle should intersect with tilted polygon', () {
      final polygonA = RectangleComponent.square(
        size: 5,
        position: Vector2(-25, 0),
        anchor: Anchor.center,
      );
      const bottomDisplacement = 1 / 18;
      final polygonB = PolygonComponent([
        Vector2(-25, -25),
        Vector2(55, -25),
        Vector2(55 + bottomDisplacement, 25),
        Vector2(-25 + bottomDisplacement, 25),
      ]);
      final intersections = geometry.intersections(polygonA, polygonB);
      expect(intersections, isNotEmpty);
    });

    testWithFlameGame(
      'hitboxes only test the edges inside their overlapping area',
      (game) async {
        final zigzagHitbox = PolygonHitbox([
          Vector2(0, 0),
          Vector2(1, 1),
          Vector2(2, 0),
          Vector2(3, 1),
          Vector2(4, 0),
          Vector2(4, 4),
          Vector2(0, 4),
        ]);
        final squareHitbox = PolygonHitbox([
          Vector2(3, 3),
          Vector2(7, 3),
          Vector2(7, 7),
          Vector2(3, 7),
        ]);
        await game.ensureAddAll([
          PositionComponent(children: [zigzagHitbox]),
          PositionComponent(children: [squareHitbox]),
        ]);

        final intersections = zigzagHitbox.intersections(squareHitbox);
        expect(
          intersections,
          unorderedEquals([Vector2(4, 3), Vector2(3, 4)]),
          reason: 'Only the edges around the overlapping corner intersect',
        );
        expect(
          squareHitbox.intersections(zigzagHitbox),
          unorderedEquals([Vector2(4, 3), Vector2(3, 4)]),
        );
      },
    );

    testWithFlameGame(
      'hitboxes that only touch along an edge still intersect',
      (game) async {
        final leftHitbox = PolygonHitbox([
          Vector2(0, 0),
          Vector2(2, 0),
          Vector2(2, 2),
          Vector2(0, 2),
        ]);
        final rightHitbox = PolygonHitbox([
          Vector2(2, 0),
          Vector2(4, 0),
          Vector2(4, 2),
          Vector2(2, 2),
        ]);
        await game.ensureAddAll([
          PositionComponent(children: [leftHitbox]),
          PositionComponent(children: [rightHitbox]),
        ]);

        expect(
          leftHitbox.intersections(rightHitbox),
          unorderedEquals([Vector2(2, 0), Vector2(2, 2)]),
          reason: 'The shared edge should be reported',
        );
      },
    );
  });

  group('Rectangle intersections tests', () {
    test('simple intersection', () {
      final rectangleA = RectangleComponent(
        position: Vector2(4, 0),
        size: Vector2.all(4),
      );
      final rectangleB = RectangleComponent(
        position: Vector2.zero(),
        size: Vector2.all(4),
      );
      final intersections = geometry.intersections(rectangleA, rectangleB);
      expect(
        intersections,
        containsAll([
          Vector2(4, 0),
          Vector2(4, 4),
        ]),
        reason: 'Missed intersections',
      );
      expect(
        intersections.length == 2,
        true,
        reason: 'Wrong number of intersections',
      );
    });

    test('flipped rectangle intersection', () {
      final rectangleA = RectangleComponent(
        position: Vector2.zero(),
        size: Vector2.all(4),
      );
      final rectangleB = RectangleComponent(
        position: Vector2.all(2),
        size: Vector2.all(4),
      );
      final intersections = geometry.intersections(rectangleA, rectangleB);
      expect(
        intersections,
        containsAll([
          Vector2(2, 4),
          Vector2(4, 2),
        ]),
        reason: 'Missed intersections',
      );
      expect(
        intersections,
        hasLength(2),
        reason: 'Wrong number of intersections',
      );

      rectangleB.flipVerticallyAroundCenter();
      final flippedIntersections = geometry.intersections(
        rectangleA,
        rectangleB,
      );

      expect(
        flippedIntersections,
        containsAll([
          Vector2(2, 4),
          Vector2(4, 2),
        ]),
        reason: 'Missed intersections',
      );
      expect(
        flippedIntersections,
        hasLength(2),
        reason: 'Wrong number of intersections',
      );

      rectangleB.flipHorizontallyAroundCenter();
      final doubleFlippedIntersections = geometry.intersections(
        rectangleA,
        rectangleB,
      );

      expect(
        doubleFlippedIntersections,
        containsAll([
          Vector2(2, 4),
          Vector2(4, 2),
        ]),
        reason: 'Missed intersections',
      );
      expect(
        doubleFlippedIntersections,
        hasLength(2),
        reason: 'Wrong number of intersections',
      );
    });

    test('vertically flipped and angled rectangle intersections', () {
      final rectangleA = RectangleComponent(
        position: Vector2.all(4),
        size: Vector2.all(4),
        angle: tau / 4,
        anchor: Anchor.center,
      );
      final rectangleB = RectangleComponent(
        position: Vector2.all(4),
        size: Vector2.all(4),
      );
      final intersections = geometry.intersections(rectangleA, rectangleB);
      expect(
        intersections,
        containsAll([
          Vector2(4, 6),
          Vector2(6, 4),
        ]),
        reason: 'Missed intersections',
      );
      expect(
        intersections,
        hasLength(2),
        reason: 'Wrong number of intersections',
      );

      rectangleB.flipVerticallyAroundCenter();
      final flippedIntersections = geometry.intersections(
        rectangleA,
        rectangleB,
      );

      expect(
        flippedIntersections,
        containsAll([
          Vector2(4, 6),
          Vector2(6, 4),
        ]),
        reason: 'Missed intersections',
      );
      expect(
        flippedIntersections,
        hasLength(2),
        reason: 'Wrong number of intersections',
      );

      rectangleB.flipHorizontallyAroundCenter();
      final doubleFlippedIntersections = geometry.intersections(
        rectangleA,
        rectangleB,
      );

      expect(
        doubleFlippedIntersections,
        containsAll([
          Vector2(4, 6),
          Vector2(6, 4),
        ]),
        reason: 'Missed intersections',
      );
      expect(
        doubleFlippedIntersections,
        hasLength(2),
        reason: 'Wrong number of intersections',
      );
    });

    testWithFlameGame(
      'horizontally flipped and angled rectangle intersections with parents',
      (game) async {
        final rectangleA = RectangleHitbox();
        final rectangleB = RectangleHitbox();
        final parentA = RectangleComponent(
          position: Vector2(1, 0),
          size: Vector2.all(4),
          children: [rectangleA],
        )..flipHorizontallyAroundCenter();
        final parentB = RectangleComponent(
          position: Vector2(2, 1),
          size: Vector2.all(4),
          children: [rectangleB],
        );
        await game.ensureAddAll([parentA, parentB]);

        final intersections = geometry.intersections(rectangleA, rectangleB);
        expect(
          intersections,
          containsAll([
            Vector2(5, 1),
            Vector2(2, 4),
          ]),
          reason: 'Missed intersections',
        );
        expect(
          intersections,
          hasLength(2),
          reason: 'Wrong number of intersections',
        );
      },
    );

    testWithFlameGame(
      'flipped and angled rectangle intersections with parents',
      (game) async {
        final rectangleA = RectangleHitbox();
        final rectangleB = RectangleHitbox();
        final parentA = RectangleComponent(
          position: Vector2(1, 0),
          size: Vector2.all(4),
          children: [rectangleA],
        )..flipVerticallyAroundCenter();
        final parentB = RectangleComponent(
          position: Vector2(2, 1),
          size: Vector2.all(4),
          children: [rectangleB],
        );
        await game.ensureAddAll([parentA, parentB]);

        final intersections = geometry.intersections(rectangleA, rectangleB);
        expect(
          intersections,
          containsAll([
            Vector2(5, 1),
            Vector2(2, 4),
          ]),
          reason: 'Missed intersections',
        );
        expect(
          intersections,
          hasLength(2),
          reason: 'Wrong number of intersections',
        );
      },
    );
  });

  group('Circle intersections tests', () {
    test('simple collision', () {
      final circleA = CircleComponent(radius: 2.0, position: Vector2(4, 0));
      final circleB = CircleComponent(radius: 2.0, position: Vector2.zero());
      final intersections = geometry.intersections(circleA, circleB);
      expect(
        intersections.contains(Vector2(4, 2)),
        true,
        reason: 'Missed one intersection',
      );
      expect(
        intersections.length == 1,
        true,
        reason: 'Wrong number of intersections',
      );
    });

    test('two point collision', () {
      final circleA = CircleComponent(radius: 2.0, position: Vector2(2, -2));
      final circleB = CircleComponent(radius: 2.0, position: Vector2(0, -2));
      final intersections = geometry.intersections(circleA, circleB).toList();
      expect(
        intersections.contains(Vector2(3.0, -1.7320508075688772)),
        true,
        reason: 'Missed one intersection',
      );
      expect(
        intersections.contains(Vector2(3.0, 1.7320508075688772)),
        true,
        reason: 'Missed one intersection',
      );
      expect(
        intersections.length == 2,
        true,
        reason: 'Wrong number of intersections',
      );
    });

    test('same size and position', () {
      final circleA = CircleComponent(radius: 4.0, position: Vector2.all(3));
      final circleB = CircleComponent(radius: 4.0, position: Vector2.all(3));
      final intersections = geometry.intersections(circleA, circleB);
      expect(
        intersections,
        containsAll([
          Vector2(11, 7),
          Vector2(7, 3),
          Vector2(3, 7),
          Vector2(7, 11),
        ]),
        reason: 'Missed intersections',
      );
      expect(
        intersections.length == 4,
        true,
        reason: 'Wrong number of intersections',
      );
    });

    test('not overlapping', () {
      final circleA = CircleComponent(
        radius: 2.0,
        position: Vector2.all(-1),
        anchor: Anchor.center,
      );
      final circleB = CircleComponent(
        radius: 2.0,
        position: Vector2.all(1.83),
        anchor: Anchor.center,
      );
      final intersections = geometry.intersections(circleA, circleB);
      expect(
        intersections.isEmpty,
        true,
        reason: 'Should not have any intersections',
      );
    });

    test('in third quadrant', () {
      final circleA = CircleComponent(
        radius: 1.0,
        position: Vector2.all(-1),
        anchor: Anchor.center,
      );
      final circleB = CircleComponent(
        radius: 1.0,
        position: Vector2.all(-2),
        anchor: Anchor.center,
      );
      final intersections = geometry.intersections(circleA, circleB).toList();
      expect(
        intersections.any((v) => v.distanceTo(Vector2(-1, -2)) < 0.000001),
        true,
      );
      expect(
        intersections.any((v) => v.distanceTo(Vector2(-2, -1)) < 0.000001),
        true,
      );
      expect(
        intersections.length == 2,
        true,
        reason: 'Wrong number of intersections',
      );
    });

    test('in different quadrants', () {
      final circleA = CircleComponent(
        radius: 2.0,
        position: Vector2.all(-1),
        anchor: Anchor.center,
      );
      final circleB = CircleComponent(
        radius: 2.0,
        position: Vector2.all(1),
        anchor: Anchor.center,
      );
      final intersections = geometry.intersections(circleA, circleB).toList();
      expect(
        intersections.any((v) => v.distanceTo(Vector2(1, -1)) < 0.000001),
        true,
      );
      expect(
        intersections.any((v) => v.distanceTo(Vector2(-1, 1)) < 0.000001),
        true,
      );
      expect(
        intersections.length == 2,
        true,
        reason: 'Wrong number of intersections',
      );
    });
  });

  group('Circle intersections in every direction', () {
    CircleComponent circleAt(Vector2 center, double radius) {
      return CircleComponent(
        radius: radius,
        position: center,
        anchor: Anchor.center,
      );
    }

    void expectOnBothCircles(
      List<Vector2> points,
      CircleComponent a,
      CircleComponent b,
    ) {
      for (final point in points) {
        expect(point.distanceTo(a.absoluteCenter), closeTo(a.radius, 1e-4));
        expect(point.distanceTo(b.absoluteCenter), closeTo(b.radius, 1e-4));
      }
    }

    final offsets = {
      'right': Vector2(3, 0),
      'left': Vector2(-3, 0),
      'down': Vector2(0, 3),
      'up': Vector2(0, -3),
      'down-right': Vector2(2, 2),
      'up-left': Vector2(-2, -2),
      'up-right': Vector2(2, -2),
      'down-left': Vector2(-2, 2),
    };

    for (final entry in offsets.entries) {
      test('two crossing circles, second one ${entry.key}', () {
        final a = circleAt(Vector2(10, 20), 2);
        final b = circleAt(Vector2(10, 20) + entry.value, 2);
        final points = geometry.intersections(a, b).toList();
        expect(points.length, 2);
        expectOnBothCircles(points, a, b);
        expect(points[0].distanceTo(points[1]), greaterThan(0.1));
      });
    }

    test('two externally tangent circles touch in one point', () {
      final a = circleAt(Vector2(10, 20), 2);
      final b = circleAt(Vector2(13, 24), 3);
      final points = geometry.intersections(a, b).toList();
      expect(points.length, 1);
      expectOnBothCircles(points, a, b);
    });

    test('anti-diagonal centers cross where the circles cross', () {
      final a = circleAt(Vector2.zero(), 1);
      final b = circleAt(Vector2(1, -1), 1);
      final points = geometry.intersections(a, b).toList();
      expect(points.length, 2);
      expect(
        points.any((v) => v.distanceTo(Vector2(1, 0)) < 0.000001),
        true,
      );
      expect(
        points.any((v) => v.distanceTo(Vector2(0, -1)) < 0.000001),
        true,
      );
    });
  });

  group('Circle-Polygon intersections tests', () {
    test('simple circle-polygon intersection', () {
      final circle = CircleComponent(
        radius: 1.0,
        position: Vector2.zero(),
        anchor: Anchor.center,
      );
      final polygon = PolygonComponent(
        [
          Vector2(1, 2),
          Vector2(2, 1),
          Vector2(1, 0),
          Vector2(0, 1),
        ],
        anchor: Anchor.center,
      );
      final intersections = geometry.intersections(circle, polygon);
      expect(
        intersections,
        containsAll([Vector2(0, 1), Vector2(1, 0)]),
        reason: 'Missed intersections',
      );
      expect(intersections.length, 2, reason: 'Wrong number of intersections');
    });

    test('single point circle-polygon intersection', () {
      final circle = CircleComponent(
        radius: 1.0,
        position: Vector2(-1, 1),
        anchor: Anchor.center,
      );
      final polygon = PolygonComponent([
        Vector2(1, 2),
        Vector2(2, 1),
        Vector2(1, 0),
        Vector2(0, 1),
      ]);
      final intersections = geometry.intersections(circle, polygon);
      expect(
        intersections.contains(Vector2(0, 1)),
        true,
        reason: 'Missed intersections',
      );
      expect(
        intersections.length == 1,
        true,
        reason: 'Wrong number of intersections',
      );
    });

    test('four point circle-polygon intersection', () {
      final circle = CircleComponent(
        radius: 1.0,
        position: Vector2.all(1),
        anchor: Anchor.center,
      );
      final polygon = PolygonComponent([
        Vector2(1, 2),
        Vector2(2, 1),
        Vector2(1, 0),
        Vector2(0, 1),
      ]);
      final intersections = geometry.intersections(circle, polygon);
      expect(
        intersections,
        containsAll([
          Vector2(1, 2),
          Vector2(2, 1),
          Vector2(1, 0),
          Vector2(0, 1),
        ]),
        reason: 'Missed intersections',
      );
      expect(
        intersections.length == 4,
        true,
        reason: 'Wrong number of intersections',
      );
    });

    test('polygon within circle, no intersections', () {
      final circle = CircleComponent(
        radius: 1.1,
        position: Vector2.all(1),
        anchor: Anchor.center,
      );
      final polygon = PolygonComponent([
        Vector2(1, 2),
        Vector2(2, 1),
        Vector2(1, 0),
        Vector2(0, 1),
      ]);
      final intersections = geometry.intersections(circle, polygon);
      expect(
        intersections.isEmpty,
        true,
        reason: 'Should not be any intersections',
      );
    });

    test('scaled circle uses its absolute center and scaled radius', () {
      final circle = CircleComponent(
        radius: 1.0,
        position: Vector2(3, 4),
        anchor: Anchor.center,
        scale: Vector2.all(2),
      );
      final segment = LineSegment(Vector2(0, 4), Vector2(6, 4));
      expect(
        circle.lineSegmentIntersections(segment),
        unorderedEquals([Vector2(1, 4), Vector2(5, 4)]),
      );
    });

    test('segment outside the radius has no intersections', () {
      final circle = CircleComponent(
        radius: 1.0,
        position: Vector2.zero(),
        anchor: Anchor.center,
      );
      expect(
        circle.lineSegmentIntersections(
          LineSegment(Vector2(5, -5), Vector2(5, 5)),
        ),
        isEmpty,
      );
      expect(
        circle.lineSegmentIntersections(
          LineSegment(Vector2(-5, 1.5), Vector2(5, 1.5)),
        ),
        isEmpty,
      );
    });
  });

  group('Solid intersections', () {
    test('solid circle enclosed by solid circle', () {
      final outerCircle = CircleComponent(
        radius: 4.0,
        anchor: Anchor.center,
      )..isSolid = true;
      final innerCircle = CircleComponent(
        radius: 2.0,
        anchor: Anchor.center,
      )..isSolid = true;
      final intersections = geometry.intersections(outerCircle, innerCircle);
      expect(
        intersections,
        {innerCircle.position},
        reason: "Should return the enclosed circle's position",
      );
    });

    test('solid circle enclosed by hollow circle', () {
      final outerCircle = CircleComponent(
        radius: 4.0,
        anchor: Anchor.center,
      );
      final innerCircle = CircleComponent(
        radius: 2.0,
        anchor: Anchor.center,
      )..isSolid = true;
      final intersections = geometry.intersections(outerCircle, innerCircle);
      expect(
        intersections.isEmpty,
        isTrue,
        reason: 'Should not contain any intersection',
      );
    });

    test('hollow circle enclosed by solid circle', () {
      final outerCircle = CircleComponent(
        radius: 4.0,
        anchor: Anchor.center,
      )..isSolid = true;
      final innerCircle = CircleComponent(
        radius: 2.0,
        anchor: Anchor.center,
      );
      final intersections = geometry.intersections(outerCircle, innerCircle);
      expect(
        intersections,
        {innerCircle.position},
        reason: "Should return the enclosed circle's position",
      );
    });

    test('solid rectangle enclosed by solid rectangle', () {
      final outerRectangle = RectangleComponent(
        size: Vector2.all(4),
        anchor: Anchor.center,
      )..isSolid = true;
      final innerRectangle = RectangleComponent(
        size: Vector2.all(2),
        anchor: Anchor.center,
      )..isSolid = true;
      final intersections = geometry.intersections(
        outerRectangle,
        innerRectangle,
      );
      expect(
        intersections,
        {innerRectangle.position},
        reason: "Should return the enclosed rectangle's position",
      );
    });

    test('solid rectangle enclosed by hollow rectangle', () {
      final outerRectangle = RectangleComponent(
        size: Vector2.all(4),
        anchor: Anchor.center,
      );
      final innerRectangle = RectangleComponent(
        size: Vector2.all(2),
        anchor: Anchor.center,
      )..isSolid = true;
      final intersections = geometry.intersections(
        outerRectangle,
        innerRectangle,
      );
      expect(
        intersections.isEmpty,
        isTrue,
        reason: 'Should not contain any intersection',
      );
    });

    test('hollow rectangle enclosed by solid rectangle', () {
      final outerRectangle = RectangleComponent(
        size: Vector2.all(4),
        anchor: Anchor.center,
      )..isSolid = true;
      final innerRectangle = RectangleComponent(
        size: Vector2.all(2),
        anchor: Anchor.center,
      );
      final intersections = geometry.intersections(
        outerRectangle,
        innerRectangle,
      );
      expect(
        intersections,
        {innerRectangle.position},
        reason: "Should return the enclosed rectangle's position",
      );
    });

    test('solid rectangle with intersections by other solid rectangle', () {
      final rectangleA = RectangleComponent(
        position: Vector2.all(1),
        size: Vector2.all(2),
      )..isSolid = true;
      final rectangleB = RectangleComponent(
        size: Vector2.all(2),
      )..isSolid = true;
      final intersections = geometry.intersections(rectangleA, rectangleB);
      expect(
        intersections,
        {Vector2(1, 2), Vector2(2, 1)},
        reason: "Should return the enclosed rectangle's position",
      );
    });

    testCollisionDetectionGame('circles as children', (game) async {
      final world = game.world;
      final outerCircle = CircleHitbox(
        radius: 4.0,
        anchor: Anchor.center,
      )..isSolid = true;
      final outerContainer = PositionComponent(
        position: Vector2.all(100),
        children: [outerCircle],
      );
      final innerCircle = CircleHitbox(
        radius: 2.0,
        anchor: Anchor.center,
      )..isSolid = true;
      final innerContainer = PositionComponent(
        position: Vector2.all(100),
        children: [innerCircle],
      );
      await world.ensureAddAll([outerContainer, innerContainer]);
      final intersections = game.collisionDetection.intersections(
        innerCircle,
        outerCircle,
      );
      expect(
        intersections,
        {innerCircle.absolutePosition},
        reason: "Should return the enclosed circle's position",
      );
    });

    test('solid circle enclosed by solid polygon', () {
      final outerPolygon = PolygonComponent(
        [
          Vector2(5, 1),
          Vector2(1, 1),
          Vector2(1, 5),
          Vector2(6, 5),
        ],
      )..isSolid = true;
      final innerCircle = CircleComponent(
        position: Vector2.all(3),
        radius: 1.5,
        anchor: Anchor.center,
      )..isSolid = true;
      final intersections = geometry.intersections(outerPolygon, innerCircle);
      expect(
        intersections,
        {innerCircle.position},
        reason: "Should return the enclosed circle's position",
      );
    });

    test('solid circle enclosed by hollow polygon', () {
      final outerPolygon = PolygonComponent(
        [
          Vector2(5, 1),
          Vector2(1, 1),
          Vector2(1, 5),
          Vector2(6, 5),
        ],
      );
      final innerCircle = CircleComponent(
        position: Vector2.all(3),
        radius: 1.5,
        anchor: Anchor.center,
      )..isSolid = true;
      final intersections = geometry.intersections(outerPolygon, innerCircle);
      expect(
        intersections.isEmpty,
        isTrue,
        reason: 'Should not contain any intersection',
      );
    });

    test('hollow circle enclosed by solid polygon', () {
      final outerPolygon = PolygonComponent(
        [
          Vector2(5, 1),
          Vector2(1, 1),
          Vector2(1, 5),
          Vector2(6, 5),
        ],
      )..isSolid = true;
      final innerCircle = CircleComponent(
        position: Vector2.all(3),
        radius: 1.5,
        anchor: Anchor.center,
      );
      final intersections = geometry.intersections(outerPolygon, innerCircle);
      expect(
        intersections,
        {innerCircle.position},
        reason: "Should return the enclosed circle's position",
      );
    });

    test('solid polygon enclosed by solid circle', () {
      final outerCircle = CircleComponent(
        position: Vector2.all(3),
        radius: 3,
        anchor: Anchor.center,
      )..isSolid = true;
      final innerPolygon = PolygonComponent(
        [
          Vector2(4, 2),
          Vector2(2, 2),
          Vector2(2, 4),
          Vector2(4.5, 4.5),
        ],
        anchor: Anchor.center,
      )..isSolid = true;
      final intersections = geometry.intersections(outerCircle, innerPolygon);
      expect(
        intersections,
        {innerPolygon.position},
        reason: "Should return the enclosed polygon's position",
      );
    });

    test('solid polygon enclosed by hollow circle', () {
      final outerCircle = CircleComponent(
        position: Vector2.all(3),
        radius: 3,
        anchor: Anchor.center,
      );
      final innerPolygon = PolygonComponent(
        [
          Vector2(4, 2),
          Vector2(2, 2),
          Vector2(2, 4),
          Vector2(4.5, 4.5),
        ],
        anchor: Anchor.center,
      )..isSolid = true;
      final intersections = geometry.intersections(outerCircle, innerPolygon);
      expect(
        intersections.isEmpty,
        isTrue,
        reason: 'Should not contain any intersection',
      );
    });

    test('hollow polygon enclosed by solid circle', () {
      final outerCircle = CircleComponent(
        position: Vector2.all(3),
        radius: 3,
        anchor: Anchor.center,
      )..isSolid = true;
      final innerPolygon = PolygonComponent(
        [
          Vector2(4, 2),
          Vector2(2, 2),
          Vector2(2, 4),
          Vector2(4.5, 4.5),
        ],
        anchor: Anchor.center,
      );
      final intersections = geometry.intersections(outerCircle, innerPolygon);
      expect(
        intersections,
        {innerPolygon.position},
        reason: "Should return the enclosed polygon's position",
      );
    });

    testWithGame<_CollisionDetectionGame>(
      'circle enclosed by solid polygon defined in clockwise (wrong) order',
      _CollisionDetectionGame.new,
      (game) async {
        final world = game.world;
        final polygonSize = Vector2.all(3);
        final innerCircle = CircleHitbox();
        final outerPolygon = PolygonHitbox.relative(
          [
            Vector2(0.5, 1.0),
            Vector2(-0.5, 1.0),
            Vector2(-1.0, 0.5),
            Vector2(-1.0, -0.5),
            Vector2(-0.5, -1.0),
            Vector2(0.5, -1.0),
            Vector2(1.0, -0.5),
            Vector2(1.0, 0.5),
          ],
          parentSize: polygonSize,
        )..isSolid = true;
        await world.ensureAddAll([
          PositionComponent(
            position: Vector2.all(3),
            size: Vector2.all(1),
            anchor: Anchor.center,
            children: [innerCircle],
          ),
          PositionComponent(
            position: Vector2.all(3),
            size: polygonSize,
            anchor: Anchor.center,
            children: [outerPolygon],
          ),
        ]);
        final intersections = game.collisionDetection.intersections(
          innerCircle,
          outerPolygon,
        );
        expect(
          intersections.isNotEmpty,
          isTrue,
          reason: "Should return the enclosed circle's position",
        );
      },
    );
  });

  group('Raycasting', () {
    runCollisionTestRegistry({
      'one hitbox': (collisionSystem) async {
        final game = collisionSystem as FlameGame;
        final world = game.world;
        await world.ensureAdd(
          PositionComponent(
            children: [RectangleHitbox()],
            position: Vector2(100, 0),
            size: Vector2.all(100),
            anchor: Anchor.center,
          ),
        );
        await game.ready();

        final ray = Ray2(
          origin: Vector2.zero(),
          direction: Vector2(1, 0),
        );
        final result = collisionSystem.collisionDetection.raycast(ray);
        expect(result?.hitbox?.parent, world.children.first);
        expect(result?.reflectionRay?.origin, closeToVector(Vector2(50, 0)));
        expect(result?.reflectionRay?.direction, closeToVector(Vector2(-1, 0)));
      },
      'multiple hitboxes after each other': (collisionSystem) async {
        final game = collisionSystem as FlameGame;
        final world = game.world;
        await world.ensureAddAll([
          for (var i = 0.0; i < 10; i++)
            PositionComponent(
              position: Vector2.all(100 + i * 10),
              size: Vector2.all(20 - i),
              anchor: Anchor.center,
            )..add(RectangleHitbox()),
        ]);
        await game.ready();
        final ray = Ray2(
          origin: Vector2.zero(),
          direction: Vector2.all(1)..normalize(),
        );
        final result = collisionSystem.collisionDetection.raycast(ray);
        expect(result?.hitbox?.parent, world.children.first);
        expect(result?.reflectionRay?.origin, closeToVector(Vector2.all(90)));
        expect(
          result?.reflectionRay?.direction,
          closeToVector(Vector2(-1, 1)..normalize()),
        );
      },
      'multiple hitboxes after each other with one ignored':
          (collisionSystem) async {
            final game = collisionSystem as FlameGame;
            final world = game.world;
            await world.ensureAddAll([
              for (var i = 0.0; i < 10; i++)
                PositionComponent(
                  position: Vector2.all(100 + i * 10),
                  size: Vector2.all(20 - i),
                  anchor: Anchor.center,
                )..add(RectangleHitbox()),
            ]);
            await game.ready();
            final ray = Ray2(
              origin: Vector2.zero(),
              direction: Vector2.all(1)..normalize(),
            );
            final result = collisionSystem.collisionDetection.raycast(
              ray,
              ignoreHitboxes: [
                world.children.first.children.first as ShapeHitbox,
              ],
            );
            expect(result?.hitbox?.parent, game.world.children.toList()[1]);
            expect(
              result?.reflectionRay?.origin,
              closeToVector(Vector2.all(100.5)),
            );
            expect(
              result?.reflectionRay?.direction,
              closeToVector(Vector2(-1, 1)..normalize()),
            );
          },
      'multiple hitboxes after each other with filter':
          (collisionSystem) async {
            final game = collisionSystem as FlameGame;
            final world = game.world;
            await world.ensureAddAll([
              for (var i = 0.0; i < 10; i++)
                PositionComponent(
                  position: Vector2.all(100 + i * 10),
                  size: Vector2.all(20 - i),
                  anchor: Anchor.center,
                )..add(RectangleHitbox()),
            ]);
            await game.ready();
            final ray = Ray2(
              origin: Vector2.zero(),
              direction: Vector2.all(1)..normalize(),
            );
            final result = collisionSystem.collisionDetection.raycast(
              ray,
              hitboxFilter: (hitbox) => hitbox.parent != world.children.first,
            );
            expect(result?.hitbox?.parent, game.world.children.toList()[1]);
            expect(
              result?.reflectionRay?.origin,
              closeToVector(Vector2.all(100.5)),
            );
            expect(
              result?.reflectionRay?.direction,
              closeToVector(Vector2(-1, 1)..normalize()),
            );
          },
      'ray with origin on hitbox corner': (collisionSystem) async {
        final game = collisionSystem as FlameGame;
        final world = game.world;
        await world.ensureAddAll([
          PositionComponent(
            position: Vector2.all(10),
            size: Vector2.all(10),
          )..add(RectangleHitbox()),
        ]);
        await game.ready();
        final ray = Ray2(
          origin: Vector2.all(10),
          direction: Vector2.all(1)..normalize(),
        );
        final result = collisionSystem.collisionDetection.raycast(ray);
        expect(result?.hitbox?.parent, world.children.first);
        expect(result?.reflectionRay?.origin, closeToVector(Vector2(20, 20)));
        expect(
          result?.reflectionRay?.direction,
          closeToVector(Vector2(1, -1)..normalize()),
        );
      },
      'raycast with maxDistance': (collisionSystem) async {
        final game = collisionSystem as FlameGame;
        final world = game.world;
        await world.ensureAddAll([
          PositionComponent(
            position: Vector2.all(20),
            size: Vector2.all(40),
            children: [RectangleHitbox()],
          ),
        ]);
        await game.ready();
        final ray = Ray2(
          origin: Vector2.all(10),
          direction: Vector2.all(1)..normalize(),
        );

        final result = RaycastResult<ShapeHitbox>();

        // No hit cast
        collisionSystem.collisionDetection.raycast(
          ray,
          maxDistance: Vector2.all(9).length,
          out: result,
        );
        expect(result.hitbox?.parent, isNull);

        // Extended cast
        collisionSystem.collisionDetection.raycast(
          ray,
          maxDistance: Vector2.all(nextFloat32(10)).length,
          out: result,
        );
        expect(result.hitbox?.parent, world.children.first);
      },
    });

    group('Rectangle hitboxes', () {
      runCollisionTestRegistry({
        'ray from within RectangleHitbox': (collisionSystem) async {
          final game = collisionSystem as FlameGame;
          final world = game.world;
          await world.ensureAddAll([
            PositionComponent(
              position: Vector2.all(0),
              size: Vector2.all(10),
            )..add(RectangleHitbox()),
          ]);
          await game.ready();
          final ray = Ray2(
            origin: Vector2.all(5),
            direction: Vector2.all(1)..normalize(),
          );
          final result = collisionSystem.collisionDetection.raycast(ray);
          expect(result?.hitbox?.parent, world.children.first);
          expect(result?.normal, closeToVector(Vector2(0, -1)));
          expect(result?.reflectionRay?.origin, closeToVector(Vector2(10, 10)));
          expect(
            result?.reflectionRay?.direction,
            closeToVector(Vector2(1, -1)..normalize()),
          );
        },
        'ray from the left of RectangleHitbox': (collisionSystem) async {
          final game = collisionSystem as FlameGame;
          final world = game.world;
          await world.ensureAddAll([
            PositionComponent(
              position: Vector2.zero(),
              size: Vector2.all(10),
            )..add(RectangleHitbox()),
          ]);
          await game.ready();
          final ray = Ray2(origin: Vector2(-5, 5), direction: Vector2(1, 0));
          final result = collisionSystem.collisionDetection.raycast(ray);
          expect(result?.hitbox?.parent, world.children.first);
          expect(result?.reflectionRay?.origin, closeToVector(Vector2(0, 5)));
          expect(
            result?.reflectionRay?.direction,
            closeToVector(Vector2(-1, 0)),
          );
        },
        'ray from the top of RectangleHitbox': (collisionSystem) async {
          final game = collisionSystem as FlameGame;
          final world = game.world;
          await world.ensureAddAll([
            PositionComponent(
              position: Vector2.zero(),
              size: Vector2.all(10),
            )..add(RectangleHitbox()),
          ]);
          await game.ready();
          final ray = Ray2(origin: Vector2(5, -5), direction: Vector2(0, 1));
          final result = collisionSystem.collisionDetection.raycast(ray);
          expect(result?.hitbox?.parent, world.children.first);
          expect(result?.reflectionRay?.origin, closeToVector(Vector2(5, 0)));
          expect(
            result?.reflectionRay?.direction,
            closeToVector(Vector2(0, -1)),
          );
        },
        'ray from the right of RectangleHitbox': (collisionSystem) async {
          final game = collisionSystem as FlameGame;
          final world = game.world;
          await world.ensureAddAll([
            PositionComponent(
              position: Vector2.zero(),
              size: Vector2.all(10),
            )..add(RectangleHitbox()),
          ]);
          await game.ready();
          final ray = Ray2(origin: Vector2(15, 5), direction: Vector2(-1, 0));
          final result = collisionSystem.collisionDetection.raycast(ray);
          expect(result?.hitbox?.parent, world.children.first);
          expect(result?.reflectionRay?.origin, closeToVector(Vector2(10, 5)));
          expect(
            result?.reflectionRay?.direction,
            closeToVector(Vector2(1, 0)),
          );
        },
        'ray from the bottom of RectangleHitbox': (collisionSystem) async {
          final game = collisionSystem as FlameGame;
          final world = game.world;
          await world.ensureAddAll([
            PositionComponent(
              position: Vector2.zero(),
              size: Vector2.all(10),
            )..add(RectangleHitbox()),
          ]);
          await game.ready();
          final ray = Ray2(origin: Vector2(5, 15), direction: Vector2(0, -1));
          final result = collisionSystem.collisionDetection.raycast(ray);
          expect(result?.hitbox?.parent, world.children.first);
          expect(result?.reflectionRay?.origin, closeToVector(Vector2(5, 10)));
          expect(
            result?.reflectionRay?.direction,
            closeToVector(Vector2(0, 1)),
          );
        },
      });
    });

    group('Circle hitboxes', () {
      runCollisionTestRegistry({
        'ray from top to bottom within CircleHitbox': (collisionSystem) async {
          final game = collisionSystem as FlameGame;
          final world = game.world;
          await world.ensureAddAll([
            PositionComponent(
              position: Vector2.zero(),
              size: Vector2.all(10),
            )..add(CircleHitbox()),
          ]);
          await game.ready();
          final ray = Ray2(origin: Vector2(5, 4), direction: Vector2(0, 1));
          final result = collisionSystem.collisionDetection.raycast(ray);
          expect(result?.hitbox?.parent, world.children.first);
          expect(result?.normal, closeToVector(Vector2(0, -1)));
          expect(result?.reflectionRay?.origin, closeToVector(Vector2(5, 10)));
          expect(
            result?.reflectionRay?.direction,
            closeToVector(Vector2(0, -1)),
          );
        },
        'ray from bottom-right to top-left within CircleHitbox':
            (collisionSystem) async {
              final game = collisionSystem as FlameGame;
              final world = game.world;
              await world.ensureAddAll([
                PositionComponent(
                  position: Vector2.zero(),
                  size: Vector2.all(10),
                )..add(CircleHitbox()),
              ]);
              await game.ready();
              final ray = Ray2(
                origin: Vector2.all(6),
                direction: Vector2.all(-1)..normalize(),
              );
              final result = collisionSystem.collisionDetection.raycast(ray);
              expect(result?.hitbox?.parent, world.children.first);
              expect(
                result?.normal,
                closeToVector(Vector2.all(0.707106781186547)),
              );
              expect(
                result?.intersectionPoint,
                closeToVector(Vector2.all(1.4644660940672631)),
              );
              expect(
                result?.reflectionRay?.direction,
                closeToVector(Vector2.all(1)..normalize(), 10e-8),
              );
            },
        'ray from bottom within CircleHitbox going down':
            (collisionSystem) async {
              final game = collisionSystem as FlameGame;
              final world = game.world;
              await world.ensureAddAll([
                PositionComponent(
                  position: Vector2.zero(),
                  size: Vector2.all(10),
                )..add(CircleHitbox()),
              ]);
              await game.ready();
              final direction = Vector2(0, 1);
              final ray = Ray2(origin: Vector2(5, 6), direction: direction);
              final result = collisionSystem.collisionDetection.raycast(ray);
              expect(result?.hitbox?.parent, world.children.first);
              expect(result?.normal, closeToVector(Vector2(0, -1)));
              expect(
                result?.intersectionPoint,
                closeToVector(Vector2(5, 10)),
              );
              expect(
                result?.reflectionRay?.direction,
                closeToVector(direction.inverted()),
              );
            },
        'ray from the left of CircleHitbox': (collisionSystem) async {
          final game = collisionSystem as FlameGame;
          final world = game.world;
          await world.ensureAddAll([
            PositionComponent(
              position: Vector2.zero(),
              size: Vector2.all(10),
            )..add(CircleHitbox()),
          ]);
          await game.ready();
          final ray = Ray2(origin: Vector2(-5, 5), direction: Vector2(1, 0));
          final result = collisionSystem.collisionDetection.raycast(ray);
          expect(result?.hitbox?.parent, world.children.first);
          expect(result?.reflectionRay?.origin, closeToVector(Vector2(0, 5)));
          expect(
            result?.reflectionRay?.direction,
            closeToVector(Vector2(-1, 0)),
          );
        },
        'ray from the top of CircleHitbox': (collisionSystem) async {
          final game = collisionSystem as FlameGame;
          final world = game.world;
          await world.ensureAddAll([
            PositionComponent(
              position: Vector2.zero(),
              size: Vector2.all(10),
            )..add(CircleHitbox()),
          ]);
          await game.ready();
          final ray = Ray2(origin: Vector2(5, -5), direction: Vector2(0, 1));
          final result = collisionSystem.collisionDetection.raycast(ray);
          expect(result?.hitbox?.parent, world.children.first);
          expect(result?.reflectionRay?.origin, closeToVector(Vector2(5, 0)));
          expect(
            result?.reflectionRay?.direction,
            closeToVector(Vector2(0, -1)),
          );
        },
        'ray from the right of CircleHitbox': (collisionSystem) async {
          final game = collisionSystem as FlameGame;
          final world = game.world;
          await world.ensureAddAll([
            PositionComponent(
              position: Vector2.zero(),
              size: Vector2.all(10),
            )..add(CircleHitbox()),
          ]);
          await game.ready();
          final ray = Ray2(origin: Vector2(15, 5), direction: Vector2(-1, 0));
          final result = collisionSystem.collisionDetection.raycast(ray);
          expect(result?.hitbox?.parent, world.children.first);
          expect(result?.reflectionRay?.origin, closeToVector(Vector2(10, 5)));
          expect(
            result?.reflectionRay?.direction,
            closeToVector(Vector2(1, 0)),
          );
        },
        'ray from the bottom of CircleHitbox': (collisionSystem) async {
          final game = collisionSystem as FlameGame;
          final world = game.world;
          await world.ensureAddAll([
            PositionComponent(
              position: Vector2.zero(),
              size: Vector2.all(10),
            )..add(CircleHitbox()),
          ]);
          await game.ready();
          final ray = Ray2(origin: Vector2(5, 15), direction: Vector2(0, -1));
          final result = collisionSystem.collisionDetection.raycast(ray);
          expect(result?.hitbox?.parent, world.children.first);
          expect(result?.reflectionRay?.origin, closeToVector(Vector2(5, 10)));
          expect(
            result?.reflectionRay?.direction,
            closeToVector(Vector2(0, 1)),
          );
        },
        'ray from the center of CircleHitbox': (collisionSystem) async {
          final game = collisionSystem as FlameGame;
          final world = game.world;
          final positionComponent = PositionComponent(
            position: Vector2.zero(),
            size: Vector2.all(10),
          )..add(CircleHitbox());
          await world.ensureAdd(positionComponent);

          await game.ready();
          final ray = Ray2(
            origin: positionComponent.absoluteCenter,
            direction: Vector2(0, -1),
          );
          final result = collisionSystem.collisionDetection.raycast(ray);
          expect(result?.hitbox?.parent, positionComponent);
          expect(result?.reflectionRay?.origin, closeToVector(Vector2(5, 0)));
          expect(
            result?.reflectionRay?.direction,
            closeToVector(Vector2(0, 1)),
          );
        },
        'ray from slightly outside of the CircleHitbox should not be counted '
            'as inside': (collisionSystem) async {
          final game = collisionSystem as FlameGame;
          final world = game.world;
          final positionComponent = PositionComponent(
            position: Vector2.zero(),
            anchor: Anchor.center,
            size: Vector2.all(120),
          )..add(CircleHitbox());
          await world.ensureAdd(positionComponent);
          await game.ready();
          final ray = Ray2(
            origin: Vector2(-38.06044293218409, -48.5986651724067),
            direction: Vector2(0.927474693393028, -0.3738859359691247),
          );
          final result = collisionSystem.collisionDetection.raycast(ray);
          expect(result?.hitbox?.parent, positionComponent);
          expect(result?.isInsideHitbox, isFalse);
        },
      });
    });

    group('raycastAll', () {
      runCollisionTestRegistry({
        'All directions and all hits': (collisionSystem) async {
          final game = collisionSystem as FlameGame;
          final world = game.world;
          await world.ensureAddAll([
            PositionComponent(
              position: Vector2(10, 0),
              size: Vector2.all(10),
            )..add(RectangleHitbox()),
            PositionComponent(
              position: Vector2(20, 10),
              size: Vector2.all(10),
            )..add(RectangleHitbox()),
            PositionComponent(
              position: Vector2(10, 20),
              size: Vector2.all(10),
            )..add(RectangleHitbox()),
            PositionComponent(
              position: Vector2(0, 10),
              size: Vector2.all(10),
            )..add(RectangleHitbox()),
          ]);
          await game.ready();
          final origin = Vector2.all(15);
          final results = collisionSystem.collisionDetection.raycastAll(
            origin,
            numberOfRays: 4,
          );
          expect(results.every((r) => r.isActive), isTrue);
          expect(results.length, 4);
        },
        'raycastAll with maxDistance': (collisionSystem) async {
          final game = collisionSystem as FlameGame;
          final world = game.world;
          await world.ensureAddAll([
            PositionComponent(
              position: Vector2(10, 0),
              size: Vector2.all(10),
            )..add(RectangleHitbox()),
            PositionComponent(
              position: Vector2(20, 10),
              size: Vector2.all(10),
            )..add(RectangleHitbox()),
            PositionComponent(
              position: Vector2(10, 20),
              size: Vector2.all(10),
            )..add(RectangleHitbox()),
            PositionComponent(
              position: Vector2(0, 10),
              size: Vector2.all(10),
            )..add(RectangleHitbox()),
          ]);
          await game.ready();
          final origin = Vector2.all(15);

          // No hit
          final results1 = collisionSystem.collisionDetection.raycastAll(
            origin,
            maxDistance: 4,
            numberOfRays: 4,
          );
          expect(results1.length, isZero);

          // Hit all four
          final results2 = collisionSystem.collisionDetection.raycastAll(
            origin,
            maxDistance: 5,
            numberOfRays: 4,
          );
          expect(results2.length, 4);
        },
        'raycastAll with one ray and a partial sweep': (collisionSystem) async {
          final game = collisionSystem as FlameGame;
          final world = game.world;
          await world.ensureAdd(
            PositionComponent(
              position: Vector2(-5, -20),
              size: Vector2.all(10),
            )..add(RectangleHitbox()),
          );
          await game.ready();
          final rays = <Ray2>[];
          final results = collisionSystem.collisionDetection.raycastAll(
            Vector2.zero(),
            numberOfRays: 1,
            sweepAngle: pi / 2,
            rays: rays,
          );
          expect(rays.single.direction, Vector2(0, -1));
          expect(results.length, 1);
          expect(results.single.hitbox?.parent, world.children.first);
        },
      });
    });

    runCollisionTestRegistry({
      'All directions and all hits': (collisionSystem) async {
        final game = collisionSystem as FlameGame;
        final world = game.world;
        await world.ensureAddAll([
          PositionComponent(
            position: Vector2(10, 0),
            size: Vector2.all(10),
          )..add(RectangleHitbox()),
          PositionComponent(
            position: Vector2(20, 10),
            size: Vector2.all(10),
          )..add(RectangleHitbox()),
          PositionComponent(
            position: Vector2(10, 20),
            size: Vector2.all(10),
          )..add(RectangleHitbox()),
          PositionComponent(
            position: Vector2(0, 10),
            size: Vector2.all(10),
          )..add(RectangleHitbox()),
        ]);
        await game.ready();
        final origin = Vector2.all(15);
        final ignoreHitbox = world.children.first.children.first as ShapeHitbox;
        final results = collisionSystem.collisionDetection.raycastAll(
          origin,
          numberOfRays: 4,
          ignoreHitboxes: [ignoreHitbox],
        );
        expect(results.any((r) => r.hitbox == ignoreHitbox), isFalse);
        expect(results.every((r) => r.isActive), isTrue);
        expect(results.length, 3);
      },
    });
  });

  group('Raytracing', () {
    runCollisionTestRegistry({
      'on single circle': (collisionSystem) async {
        final game = collisionSystem as FlameGame;
        final world = game.world;
        final circle = CircleComponent(
          radius: 10.0,
          position: Vector2.all(20),
          anchor: Anchor.center,
        )..add(CircleHitbox());
        await world.ensureAdd(circle);
        final ray = Ray2(
          origin: Vector2(0, 10),
          direction: Vector2.all(1.0)..normalize(),
        );
        final results = collisionSystem.collisionDetection.raytrace(ray);
        expect(results.length, 1);
        expect(results.first.isActive, isTrue);
        expect(results.first.isInsideHitbox, isFalse);
        expect(results.first.intersectionPoint, Vector2(10, 20));
        final reflectionRay = results.first.reflectionRay;
        expect(reflectionRay?.origin, Vector2(10, 20));
        expect(reflectionRay?.direction, Vector2(-1, 1)..normalize());
        expect(results.first.normal, Vector2(-1, 0));
      },
      'on single rectangle': (game) async {
        final world = (game as FlameGame).world;
        final rectangle = RectangleComponent(
          position: Vector2.all(20),
          size: Vector2.all(20),
          anchor: Anchor.center,
        )..add(RectangleHitbox());
        await world.ensureAdd(rectangle);
        final ray = Ray2(
          origin: Vector2(0, 10),
          direction: Vector2.all(1.0)..normalize(),
        );
        final results = game.collisionDetection.raytrace(ray);
        expect(results.length, 1);
        expect(results.first.isActive, isTrue);
        expect(results.first.isInsideHitbox, isFalse);
        expect(results.first.intersectionPoint, Vector2(10, 20));
        final reflectionRay = results.first.reflectionRay;
        expect(reflectionRay?.origin, Vector2(10, 20));
        expect(reflectionRay?.direction, Vector2(-1, 1)..normalize());
        expect(results.first.normal, Vector2(-1, 0));
      },
      'on single rectangle with ray with negative X': (game) async {
        final world = (game as FlameGame).world;
        final rectangle = RectangleComponent(
          position: Vector2(-20, 40),
          size: Vector2.all(20),
          anchor: Anchor.center,
        )..add(RectangleHitbox());
        await world.ensureAdd(rectangle);
        final ray = Ray2(
          origin: Vector2(10, 20),
          direction: Vector2(-1, 1)..normalize(),
        );
        final results = game.collisionDetection.raytrace(ray);
        expect(results.length, 1);
        expect(results.first.isActive, isTrue);
        expect(results.first.isInsideHitbox, isFalse);
        expect(results.first.intersectionPoint, Vector2(-10, 40));
        final reflectionRay = results.first.reflectionRay;
        expect(reflectionRay?.origin, Vector2(-10, 40));
        expect(reflectionRay?.direction, Vector2(1, 1)..normalize());
        expect(results.first.normal, Vector2(1, 0));
      },
      'on two circles': (game) async {
        final world = (game as FlameGame).world;
        final circle1 = CircleComponent(
          position: Vector2.all(20),
          radius: 10,
          anchor: Anchor.center,
        )..add(CircleHitbox());
        final circle2 = CircleComponent(
          position: Vector2(-20, 40),
          radius: 10,
          anchor: Anchor.center,
        )..add(CircleHitbox());
        await world.ensureAddAll([circle1, circle2]);
        final ray = Ray2(
          origin: Vector2(0, 10),
          direction: Vector2.all(1.0)..normalize(),
        );
        final results = game.collisionDetection.raytrace(ray).toList();
        expect(results.length, 2);
        expect(results.every((e) => e.isActive), isTrue);
        expect(results.every((e) => e.isInsideHitbox), isFalse);
        // First box
        expect(results[0].intersectionPoint, Vector2(10, 20));
        expect(results[0].normal, Vector2(-1, 0));
        final reflectionRay1 = results[0].reflectionRay;
        expect(reflectionRay1?.origin, Vector2(10, 20));
        expect(reflectionRay1?.direction, Vector2(-1, 1)..normalize());
        final results2 = game.collisionDetection.raytrace(reflectionRay1!);
        expect(results2.length, 1);
        // Second box
        expect(results[1].intersectionPoint, Vector2(-10, 40));
        expect(results[1].normal, Vector2(1, 0));
        final reflectionRay2 = results[1].reflectionRay;
        expect(reflectionRay2?.origin, Vector2(-10, 40));
        expect(reflectionRay2?.direction, Vector2(1, 1)..normalize());
      },
      'on two rectangles': (game) async {
        final world = (game as FlameGame).world;
        final rectangle1 = RectangleComponent(
          position: Vector2.all(20),
          size: Vector2.all(20),
          anchor: Anchor.center,
        )..add(RectangleHitbox());
        final rectangle2 = RectangleComponent(
          position: Vector2(-20, 40),
          size: Vector2.all(20),
          anchor: Anchor.center,
        )..add(RectangleHitbox());
        await world.ensureAddAll([rectangle1, rectangle2]);
        final ray = Ray2(
          origin: Vector2(0, 10),
          direction: Vector2.all(1.0)..normalize(),
        );
        final results = game.collisionDetection.raytrace(ray).toList();
        expect(results.length, 2);
        expect(results.every((e) => e.isActive), isTrue);
        expect(results.every((e) => e.isInsideHitbox), isFalse);
        // First box
        expect(results[0].intersectionPoint, Vector2(10, 20));
        expect(results[0].normal, Vector2(-1, 0));
        final reflectionRay1 = results[0].reflectionRay;
        expect(reflectionRay1?.origin, Vector2(10, 20));
        expect(reflectionRay1?.direction, Vector2(-1, 1)..normalize());
        final results2 = game.collisionDetection
            .raytrace(reflectionRay1!)
            .toList();
        expect(results2.length, 1);
        // Second box
        expect(results[1].intersectionPoint, Vector2(-10, 40));
        expect(results[1].normal, Vector2(1, 0));
        final reflectionRay2 = results[1].reflectionRay;
        expect(reflectionRay2?.origin, Vector2(-10, 40));
        expect(reflectionRay2?.direction, Vector2(1, 1)..normalize());
      },
      'on two rectangles with one ignored': (game) async {
        final world = (game as FlameGame).world;
        final rectangle1 = RectangleComponent(
          position: Vector2.all(20),
          size: Vector2.all(20),
          anchor: Anchor.center,
        )..add(RectangleHitbox());
        final rectangle2 = RectangleComponent(
          position: Vector2(-20, 40),
          size: Vector2.all(20),
          anchor: Anchor.center,
        )..add(RectangleHitbox());
        await world.ensureAddAll([rectangle1, rectangle2]);
        final ray = Ray2(
          origin: Vector2(0, 10),
          direction: Vector2.all(1.0)..normalize(),
        );
        final ignoreHitbox =
            world.children.toList()[1].children.first as ShapeHitbox;
        final results = game.collisionDetection
            .raytrace(ray, ignoreHitboxes: [ignoreHitbox])
            .toList();
        expect(results.length, 1);
        expect(results.every((e) => e.isActive), isTrue);
        expect(results.every((e) => e.isInsideHitbox), isFalse);
        // First box
        expect(results[0].intersectionPoint, Vector2(10, 20));
        expect(results[0].normal, Vector2(-1, 0));
        final reflectionRay1 = results[0].reflectionRay;
        expect(reflectionRay1?.origin, Vector2(10, 20));
        expect(reflectionRay1?.direction, Vector2(-1, 1)..normalize());
        final results2 = game.collisionDetection
            .raytrace(reflectionRay1!)
            .toList();
        expect(results2.length, 1);
      },
      'on a rectangle within another': (game) async {
        final world = (game as FlameGame).world;
        final rectangle1 = RectangleComponent(
          position: Vector2.all(20),
          size: Vector2.all(20),
        )..add(RectangleHitbox());
        final rectangle2 = RectangleComponent(
          size: Vector2.all(200),
        )..add(RectangleHitbox());
        await world.ensureAddAll([rectangle1, rectangle2]);
        final ray = Ray2(
          origin: Vector2(20, 10),
          direction: Vector2.all(1.0)..normalize(),
        );
        final results = game.collisionDetection.raytrace(ray).toList();
        expect(results.length, 10);
        expect(results.every((e) => e.isActive), isTrue);
        expect(results[0].isInsideHitbox, isFalse);
        expect(results[1].isInsideHitbox, isTrue);
        // First box
        expect(results[0].intersectionPoint, Vector2(30, 20));
        expect(results[0].normal, Vector2(0, -1));
        final reflectionRay1 = results[0].reflectionRay;
        expect(reflectionRay1?.origin, Vector2(30, 20));
        expect(reflectionRay1?.direction, Vector2(1, -1)..normalize());
        final results2 = game.collisionDetection
            .raytrace(reflectionRay1!)
            .toList();
        expect(results2.length, 10);
        // Second box
        expect(results[1].intersectionPoint, Vector2(50, 0));
        expect(results[1].normal, Vector2(0, 1));
        final reflectionRay2 = results[1].reflectionRay;
        expect(reflectionRay2?.origin, Vector2(50, 0));
        expect(reflectionRay2?.direction, Vector2(1, 1)..normalize());
      },
      'make sure that ray does not escape circle hitbox': (game) async {
        final world = (game as FlameGame).world;
        final circle = CircleComponent(
          position: Vector2(0, 0),
          radius: 5,
          anchor: Anchor.center,
        )..add(CircleHitbox());
        await world.ensureAdd(circle);
        final ray = Ray2(
          origin: Vector2(0, 0),
          direction: Vector2(1.0, 0),
        );
        final results = game.collisionDetection.raytrace(ray);
        expect(results.length, 10);
        expect(results.first.isActive, isTrue);
        expect(results.first.isInsideHitbox, isTrue);
        expect(
          results.first.intersectionPoint,
          Vector2(5, 0),
        );
        final reflectionRay = results.first.reflectionRay;
        expect(reflectionRay?.origin, Vector2(5, 0));
        expect(reflectionRay?.direction, Vector2(-1, 0)..normalize());
        expect(results.first.normal, Vector2(-1, 0));
      },

      // Regression test for a crash in CircleHitbox.rayIntersection.
      //
      // After each bounce, raytrace() reuses the same RaycastResult object
      // from the `out` list. The reflected direction from one bounce becomes
      // the incident direction for the next. Each call to reflect() introduces
      // a tiny floating-point rounding error, so after many bounces the
      // direction vector's length drifts slightly away from 1.0.
      //
      // Ray2 requires directions to have length² within 1e-6 of 1.0. Once the
      // drift exceeds that threshold, the next call to Ray2.setWith (which
      // stores the reflected direction into the next ray) fires an assertion:
      //   'direction must be normalized'
      //
      // Concrete values from a live failure:
      //   incidentDir.length2   = 1.0000009335  (just under the threshold)
      //   reflectionDir.length2 = 1.0000010253  (just over — assertion fires)
      //
      // To reproduce this deterministically in a test, we inject a direction
      // that is already above the threshold by writing directly to the
      // direction vector (bypassing the Ray2 setter, which would reject it).
      // reflect() then preserves the drift and passes it to setWith, which
      // triggers the assertion.
      //
      // The fix is to call normalize() on the reflected direction before
      // passing it to Ray2, so the drift is corrected on every bounce.
      'CircleHitbox raycast does not throw when incident direction has drift':
          (game) async {
            final world = (game as FlameGame).world;
            // Circle at (0, 20) r=10, anchor center — a ray from the
            // origin pointing up will hit it at (0, 10).
            final circle = CircleComponent(
              position: Vector2(0, 20),
              radius: 10,
              anchor: Anchor.center,
            )..add(CircleHitbox());
            await world.ensureAdd(circle);

            // Start with a valid unit direction so Ray2 accepts it.
            final ray = Ray2(
              origin: Vector2.zero(),
              direction: Vector2(0, 1),
            );
            // Inject a direction whose length² exceeds the 1e-6 threshold
            // by writing to the direction vector directly, bypassing the
            // Ray2 setter (which would reject it). This simulates the drift
            // that builds up across many bounces in a real raytrace session.
            // length² = (sqrt(1+2e-6))² = 1+2e-6, just above 1+1e-6.
            ray.direction.setValues(0.0, sqrt(1.0 + 2e-6));

            // Without the fix, reflect() passes the drifted direction to
            // Ray2.setWith, which fires the assertion. With the fix,
            // normalize() corrects the length before it reaches Ray2.
            expect(
              () => game.collisionDetection.raycast(ray),
              returnsNormally,
              reason:
                  'raycast on a CircleHitbox must not throw when the ray '
                  'direction has accumulated normalization drift',
            );
          },

      // Same regression test for RectangleHitbox. RectangleHitbox uses the
      // PolygonRayIntersection mixin which has the same reflect() pattern and
      // therefore the same bug.
      'RectangleHitbox raycast does not throw when '
          'incident direction has drift': (game) async {
        final world = (game as FlameGame).world;
        // Rectangle positioned so a ray from the origin pointing
        // right will hit it.
        final rect = RectangleComponent(
          position: Vector2(20, -5),
          size: Vector2(10, 10),
        )..add(RectangleHitbox());
        await world.ensureAdd(rect);

        final ray = Ray2(
          origin: Vector2.zero(),
          direction: Vector2(1, 0),
        );
        // Same drift injection as the CircleHitbox test above.
        ray.direction.setValues(sqrt(1.0 + 2e-6), 0.0);

        expect(
          () => game.collisionDetection.raycast(ray),
          returnsNormally,
          reason:
              'raycast on a RectangleHitbox must not throw when the ray '
              'direction has accumulated normalization drift',
        );
      },

      'ray does not escape circle at high depth from center': (game) async {
        final world = (game as FlameGame).world;
        final circle = CircleComponent(
          position: Vector2.all(100),
          radius: 50,
          anchor: Anchor.center,
        )..add(CircleHitbox());
        await world.ensureAdd(circle);

        final ray = Ray2(
          origin: Vector2.all(100),
          direction: Vector2.all(1)..normalize(),
        );
        final results = game.collisionDetection
            .raytrace(ray, maxDepth: 1000)
            .toList();
        expect(results.length, 1000);

        final center = Vector2.all(100);
        for (final result in results) {
          final dist = result.intersectionPoint!.distanceTo(center);
          expect(dist, closeTo(50, 0.1));
          expect(result.isInsideHitbox, isTrue);
        }
      },

      'ray does not escape circle at various angles': (game) async {
        final world = (game as FlameGame).world;
        final circle = CircleComponent(
          position: Vector2.zero(),
          radius: 100,
          anchor: Anchor.center,
        )..add(CircleHitbox());
        await world.ensureAdd(circle);

        for (var angle = 0.1; angle < pi; angle += 0.3) {
          final ray = Ray2(
            origin: Vector2.all(10),
            direction: Vector2(cos(angle), sin(angle)),
          );
          final results = game.collisionDetection
              .raytrace(ray, maxDepth: 500)
              .toList();
          expect(
            results.length,
            500,
            reason:
                'ray escaped at angle $angle after ${results.length} '
                'bounces',
          );
        }
      },

      'ray bouncing between circle and rotated rectangle does not escape':
          (game) async {
            final world = (game as FlameGame).world;
            // Reproduce the example app layout: a large circle with a rotated
            // rectangle inside, forcing the ray to bounce between both shapes.
            final circle = CircleComponent(
              position: Vector2.all(300),
              radius: 200,
              anchor: Anchor.center,
            )..add(CircleHitbox());
            final rect = RectangleComponent(
              position: Vector2(350, 280),
              size: Vector2(150, 80),
              angle: tau / 10,
              anchor: Anchor.center,
            )..add(RectangleHitbox());
            await world.ensureAddAll([circle, rect]);

            final ray = Ray2(
              origin: Vector2(200, 250),
              direction: Vector2(1, 0.3)..normalize(),
            );
            final results = game.collisionDetection
                .raytrace(ray, maxDepth: 500)
                .toList();
            expect(
              results.length,
              500,
              reason:
                  'ray escaped after ${results.length} bounces between circle '
                  'and rotated rectangle',
            );
          },
    });
  });

  group('collisionsCompletedNotifier', () {
    runCollisionTestRegistry({
      'collisionsCompletedNotifier calls listeners': (game) async {
        var calledTimes = 0;
        final listeners = List.generate(
          10,
          (_) =>
              () => calledTimes++,
        );
        for (final listener in listeners) {
          game.collisionDetection.collisionsCompletedNotifier.addListener(
            listener,
          );
        }
        game.update(0);
        expect(calledTimes, listeners.length);
      },
    });
  });

  group('Scaled CircleHitbox', () {
    group('Circle-Circle intersections with scale', () {
      test('scaled circles collide when unscaled would not', () {
        final circleA = CircleComponent(
          radius: 1.0,
          position: Vector2.zero(),
          anchor: Anchor.center,
          scale: Vector2.all(3),
        );
        final circleB = CircleComponent(
          radius: 1.0,
          position: Vector2(4, 0),
          anchor: Anchor.center,
        );
        // Without scale: distance=4, radiusA+radiusB=2 -> no collision.
        // With scale: scaledRadiusA=3, so 3+1=4 -> should just touch.
        final intersections = geometry.intersections(circleA, circleB);
        expect(
          intersections.isNotEmpty,
          isTrue,
          reason: 'Scaled circle should intersect with the other circle',
        );
      });

      test('unscaled circles that just miss do not collide', () {
        final circleA = CircleComponent(
          radius: 1.0,
          position: Vector2.zero(),
          anchor: Anchor.center,
        );
        final circleB = CircleComponent(
          radius: 1.0,
          position: Vector2(4, 0),
          anchor: Anchor.center,
        );
        final intersections = geometry.intersections(circleA, circleB);
        expect(
          intersections.isEmpty,
          isTrue,
          reason: 'Unscaled circles should not collide at this distance',
        );
      });

      test('both circles scaled', () {
        final circleA = CircleComponent(
          radius: 1.0,
          position: Vector2.zero(),
          anchor: Anchor.center,
          scale: Vector2.all(2),
        );
        final circleB = CircleComponent(
          radius: 1.0,
          position: Vector2(3, 0),
          anchor: Anchor.center,
          scale: Vector2.all(2),
        );
        // scaledRadiusA=2, scaledRadiusB=2, distance=3 -> 2+2=4 > 3 -> collide
        final intersections = geometry.intersections(circleA, circleB);
        expect(
          intersections.isNotEmpty,
          isTrue,
          reason: 'Both scaled circles should collide',
        );
      });

      test('flipped circles collide', () {
        final circleA = CircleComponent(
          radius: 10.0,
          position: Vector2.zero(),
          anchor: Anchor.center,
        );
        final circleB = CircleComponent(
          radius: 10.0,
          position: Vector2(15, 0),
          anchor: Anchor.center,
          scale: Vector2(-1, 1),
        );
        expect(circleB.scaledRadius, 10);
        final intersections = geometry.intersections(circleA, circleB);
        expect(
          intersections,
          hasLength(2),
          reason: 'A flipped circle should collide like a regular one',
        );
      });
    });

    group('Circle-Polygon intersections with scale', () {
      test('scaled circle intersects polygon when unscaled would not', () {
        final circle = CircleComponent(
          radius: 1.0,
          position: Vector2.zero(),
          anchor: Anchor.center,
          scale: Vector2.all(3),
        );
        final polygon = PolygonComponent(
          [
            Vector2(2, -1),
            Vector2(3, -1),
            Vector2(3, 1),
            Vector2(2, 1),
          ],
          anchor: Anchor.center,
        );
        // Without scale: radius=1, polygon starts at x=2 -> no intersection.
        // With scale: scaledRadius=3 -> circle extends to x=3 -> intersects.
        final intersections = geometry.intersections(circle, polygon);
        expect(
          intersections.isNotEmpty,
          isTrue,
          reason:
              'Scaled circle should intersect polygon that unscaled would miss',
        );
      });
    });

    group('Raycasting with scaled CircleHitbox', () {
      runCollisionTestRegistry({
        'ray hits scaled CircleHitbox': (collisionSystem) async {
          final game = collisionSystem as FlameGame;
          final world = game.world;
          await world.ensureAddAll([
            PositionComponent(
              position: Vector2.zero(),
              size: Vector2.all(10),
              scale: Vector2.all(2),
            )..add(CircleHitbox()),
          ]);
          await game.ready();
          // Scaled radius is 10 (5 * 2), center at (10, 10).
          // A ray from (25, 10) going left should hit the scaled circle.
          final ray = Ray2(
            origin: Vector2(25, 10),
            direction: Vector2(-1, 0),
          );
          final result = collisionSystem.collisionDetection.raycast(ray);
          expect(
            result?.hitbox?.parent,
            world.children.first,
            reason: 'Ray should hit the scaled CircleHitbox',
          );
        },
        'ray misses unscaled CircleHitbox at same distance':
            (collisionSystem) async {
              final game = collisionSystem as FlameGame;
              final world = game.world;
              await world.ensureAddAll([
                PositionComponent(
                  position: Vector2.zero(),
                  size: Vector2.all(10),
                )..add(CircleHitbox()),
              ]);
              await game.ready();
              // Unscaled radius is 5, center at (5, 5).
              // A ray at y=5 from x=25 going left would hit at x=10, but
              // let's shoot from outside the unscaled range at a tangent.
              final ray = Ray2(
                origin: Vector2(25, 12),
                direction: Vector2(-1, 0),
              );
              final result = collisionSystem.collisionDetection.raycast(ray);
              expect(
                result,
                isNull,
                reason:
                    'Ray should miss the unscaled CircleHitbox at this '
                    'position',
              );
            },
        'ray hits the near side of a flipped CircleHitbox':
            (
              collisionSystem,
            ) async {
              final game = collisionSystem as FlameGame;
              final world = game.world;
              await world.ensureAddAll([
                PositionComponent(
                  position: Vector2.zero(),
                  size: Vector2.all(10),
                  anchor: Anchor.center,
                  scale: Vector2(-1, 1),
                )..add(CircleHitbox()),
              ]);
              await game.ready();
              // The circle is centered at (0, 0) with a radius of 5, so a ray
              // going right from (-20, 0) should hit it at (-5, 0).
              final ray = Ray2(
                origin: Vector2(-20, 0),
                direction: Vector2(1, 0),
              );
              final result = collisionSystem.collisionDetection.raycast(ray);
              expect(result?.hitbox?.parent, world.children.first);
              expect(result?.intersectionPoint, Vector2(-5, 0));
              expect(result?.distance, 15);
            },
        'ray from within scaled CircleHitbox': (collisionSystem) async {
          final game = collisionSystem as FlameGame;
          final world = game.world;
          await world.ensureAddAll([
            PositionComponent(
              position: Vector2.zero(),
              size: Vector2.all(10),
              scale: Vector2.all(3),
            )..add(CircleHitbox()),
          ]);
          await game.ready();
          // Scaled radius is 15 (5 * 3), center at (15, 15).
          // A point at (20, 15) is inside the scaled circle (dist=5 < 15).
          final ray = Ray2(
            origin: Vector2(20, 15),
            direction: Vector2(1, 0),
          );
          final result = collisionSystem.collisionDetection.raycast(ray);
          expect(
            result?.hitbox?.parent,
            world.children.first,
            reason: 'Ray from within scaled CircleHitbox should hit',
          );
          expect(
            result?.isInsideHitbox,
            isTrue,
            reason: 'Ray origin should be detected as inside the hitbox',
          );
        },
      });
    });

    group('Collision callbacks with scaled CircleHitbox', () {
      runCollisionTestRegistry({
        'scaled circle hitboxes trigger collision callbacks': (game) async {
          final componentA = PositionComponent(
            position: Vector2.zero(),
            size: Vector2.all(10),
            scale: Vector2.all(2),
          );
          final componentB = PositionComponent(
            position: Vector2(15, 0),
            size: Vector2.all(10),
          );
          final hitboxA = CircleHitbox();
          final hitboxB = CircleHitbox();
          componentA.add(hitboxA);
          componentB.add(hitboxB);
          await game.ensureAddAll([componentA, componentB]);
          // componentA: center=(10,10), scaledRadius=10
          // componentB: center=(20,5), scaledRadius=5
          // distance = sqrt(100+25)=~11.18, sum of radii=15 -> should collide
          game.update(0);
          expect(
            hitboxA.isColliding,
            isTrue,
            reason: 'Scaled CircleHitbox A should be colliding',
          );
          expect(
            hitboxB.isColliding,
            isTrue,
            reason: 'CircleHitbox B should be colliding with scaled A',
          );
        },
        'unscaled circle hitboxes do not collide at same distance':
            (game) async {
              final componentA = PositionComponent(
                position: Vector2.zero(),
                size: Vector2.all(10),
              );
              final componentB = PositionComponent(
                position: Vector2(15, 0),
                size: Vector2.all(10),
              );
              final hitboxA = CircleHitbox();
              final hitboxB = CircleHitbox();
              componentA.add(hitboxA);
              componentB.add(hitboxB);
              await game.ensureAddAll([componentA, componentB]);
              // componentA: center=(5,5), radius=5
              // componentB: center=(20,5), radius=5
              // distance = 15, sum of radii=10 -> should NOT collide
              game.update(0);
              expect(
                hitboxA.isColliding,
                isFalse,
                reason: 'Unscaled CircleHitbox A should not be colliding',
              );
            },
      });
    });

    group('Hitboxes with parent non-uniform scale and rotation', () {
      runCollisionTestRegistry({
        'parent non-uniform scale (2,1) + child rotation pi/2': (game) async {
          // Parent scaled (2,1) with child rotated 90 degrees.
          // The correct transform produces global vertices at roughly
          // (0,0), (-20,0), (-20,10), (0,10).
          final parent = PositionComponent(
            position: Vector2.zero(),
            size: Vector2.all(10),
            scale: Vector2(2, 1),
          );
          final child = PositionComponent(
            position: Vector2.zero(),
            size: Vector2.all(10),
            angle: pi / 2,
          );
          final hitboxA = RectangleHitbox();
          child.add(hitboxA);
          parent.add(child);

          // Block from (-2,3) to (2,7) straddles the right edge at x=0.
          final blockComp = PositionComponent(
            position: Vector2(-2, 3),
            size: Vector2.all(4),
          );
          final hitboxB = RectangleHitbox();
          blockComp.add(hitboxB);

          await game.ensureAddAll([parent, blockComp]);
          game.update(0);
          expect(
            hitboxA.isColliding,
            isTrue,
            reason:
                'Hitbox with parent non-uniform scale and child rotation '
                'should collide with correctly positioned block',
          );
        },
        'parent flip (-1,1) + child rotation + polygon hitbox': (game) async {
          // Parent flipped on x-axis, child rotated 45 degrees.
          // Produces a diamond at roughly (30,0),(23,7),(30,14),(37,7).
          final parent = PositionComponent(
            position: Vector2(30, 0),
            size: Vector2.all(10),
            scale: Vector2(-1, 1),
          );
          final child = PositionComponent(
            position: Vector2.zero(),
            size: Vector2.all(10),
            angle: pi / 4,
          );
          final hitbox = PolygonHitbox([
            Vector2(0, 0),
            Vector2(10, 0),
            Vector2(10, 10),
            Vector2(0, 10),
          ]);
          child.add(hitbox);
          parent.add(child);

          // Block from (21,5) to (25,9) straddles the left edge.
          final blockComp = PositionComponent(
            position: Vector2(21, 5),
            size: Vector2.all(4),
          );
          final hitboxB = RectangleHitbox();
          blockComp.add(hitboxB);

          await game.ensureAddAll([parent, blockComp]);
          game.update(0);
          expect(
            hitbox.isColliding,
            isTrue,
            reason:
                'Flipped parent + rotated child polygon hitbox should '
                'collide correctly',
          );
        },
        'nested 3-level hierarchy: grandparent scale + parent rotation + '
            'child hitbox': (game) async {
          // Grandparent scaled (2,1), parent rotated 90 degrees at (5,5).
          // Produces global vertices at (-10,5),(-10,15),(10,15),(10,5).
          final grandparent = PositionComponent(
            position: Vector2.zero(),
            size: Vector2.all(20),
            scale: Vector2(2, 1),
          );
          final midParent = PositionComponent(
            position: Vector2(5, 5),
            size: Vector2.all(10),
            angle: pi / 2,
          );
          final child = PositionComponent(
            position: Vector2.zero(),
            size: Vector2.all(10),
          );
          final hitbox = RectangleHitbox();
          child.add(hitbox);
          midParent.add(child);
          grandparent.add(midParent);

          // Block from (-12,8) to (-8,12) straddles the left edge at x=-10.
          final blockComp = PositionComponent(
            position: Vector2(-12, 8),
            size: Vector2.all(4),
          );
          final hitboxB = RectangleHitbox();
          blockComp.add(hitboxB);

          await game.ensureAddAll([grandparent, blockComp]);
          game.update(0);
          expect(
            hitbox.isColliding,
            isTrue,
            reason:
                '3-level nested hierarchy with scale + rotation should '
                'produce correct collision detection',
          );
        },
      });
    });
  });
}

class _CollisionDetectionGame() extends FlameGame with HasCollisionDetection;
