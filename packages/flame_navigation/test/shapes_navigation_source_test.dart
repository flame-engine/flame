import 'package:flame/extensions.dart';
import 'package:flame_navigation/flame_navigation.dart';
import 'package:test/test.dart';

void main() {
  group('ShapesNavigationSource', () {
    test('collects the shapes it was given', () {
      final circle = NavigationCircle(Vector2.zero(), 1);
      final source = ShapesNavigationSource([circle]);
      expect(source.collect(), [circle]);
    });

    test('collects the shapes added later', () {
      final source = ShapesNavigationSource();
      final circle = NavigationCircle(Vector2.zero(), 1);
      source.shapes.add(circle);
      expect(source.collect(), [circle]);
    });
  });
}
