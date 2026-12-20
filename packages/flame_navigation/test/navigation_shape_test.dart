import 'package:flame/extensions.dart';
import 'package:flame_navigation/flame_navigation.dart';
import 'package:test/test.dart';

void main() {
  group('NavigationPolygon', () {
    test('is an obstacle by default', () {
      final polygon = NavigationPolygon.rect(const Rect.fromLTWH(0, 0, 1, 1));
      expect(polygon.area, NavigationArea.blocked);
      expect(polygon.isObstacle, isTrue);
    });

    test('can mark an area instead', () {
      final polygon = NavigationPolygon.rect(
        const Rect.fromLTWH(0, 0, 1, 1),
        area: 3,
      );
      expect(polygon.area, 3);
      expect(polygon.isObstacle, isFalse);
    });

    test('covers a rectangle', () {
      final polygon = NavigationPolygon.rect(
        const Rect.fromLTWH(1, 2, 3, 4),
      );
      expect(polygon.vertices, [
        Vector2(1, 2),
        Vector2(4, 2),
        Vector2(4, 6),
        Vector2(1, 6),
      ]);
      expect(polygon.bounds, const Rect.fromLTRB(1, 2, 4, 6));
    });

    test('has the bounds of a concave polygon', () {
      final polygon = NavigationPolygon([
        Vector2(0, 0),
        Vector2(4, -1),
        Vector2(2, 1),
        Vector2(5, 3),
        Vector2(-2, 2),
      ]);
      expect(polygon.bounds, const Rect.fromLTRB(-2, -1, 5, 3));
    });

    test('needs at least three vertices', () {
      expect(
        () => NavigationPolygon([Vector2.zero(), Vector2(1, 0)]),
        throwsA(isA<AssertionError>()),
      );
    });

    test('needs an area that exists', () {
      expect(
        () => NavigationPolygon.rect(
          const Rect.fromLTWH(0, 0, 1, 1),
          area: NavigationArea.count,
        ),
        throwsA(isA<AssertionError>()),
      );
    });
  });

  group('NavigationCircle', () {
    test('has the bounds of the circle', () {
      final circle = NavigationCircle(Vector2(3, 4), 2);
      expect(circle.isObstacle, isTrue);
      expect(circle.bounds, const Rect.fromLTRB(1, 2, 5, 6));
    });

    test('needs a radius that is not negative', () {
      expect(
        () => NavigationCircle(Vector2.zero(), -1),
        throwsA(isA<AssertionError>()),
      );
    });
  });
}
