import 'package:flame/extensions.dart';
import 'package:flame_navigation/flame_navigation.dart';
import 'package:test/test.dart';

void main() {
  group('NavigationPath', () {
    test('measures its length', () {
      final path = NavigationPath(
        [Vector2(0, 0), Vector2(3, 4), Vector2(3, 10)],
        NavigationPathStatus.complete,
      );
      expect(path.length, 11);
      expect(path.isComplete, isTrue);
      expect(path.isEmpty, isFalse);
    });

    test('is not complete when it only gets close to the target', () {
      final path = NavigationPath(
        [Vector2(0, 0), Vector2(1, 0)],
        NavigationPathStatus.partial,
      );
      expect(path.isComplete, isFalse);
    });

    test('has an empty path that goes nowhere', () {
      expect(NavigationPath.empty.isEmpty, isTrue);
      expect(NavigationPath.empty.isComplete, isFalse);
      expect(NavigationPath.empty.status, NavigationPathStatus.none);
      expect(NavigationPath.empty.length, 0);
    });

    test('has a length of zero with a single waypoint', () {
      final path = NavigationPath(
        [Vector2(2, 2)],
        NavigationPathStatus.complete,
      );
      expect(path.length, 0);
    });
  });
}
