import 'package:flame_studio/repositories/repositories.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(ComponentCornerRadius, () {
    test('defaults to square corners', () {
      expect(ComponentCornerRadius.zero.radius, equals(0));
      expect(ComponentCornerRadius.zero.isRounded, isFalse);
      expect(const ComponentCornerRadius(radius: 4).isRounded, isTrue);
    });

    test('round-trips through JSON', () {
      const cornerRadius = ComponentCornerRadius(radius: 4.5);

      expect(
        ComponentCornerRadius.fromJson(cornerRadius.toJson()),
        equals(cornerRadius),
      );
    });

    test('reads integers', () {
      expect(
        ComponentCornerRadius.fromJson(const {'radius': 3}),
        equals(const ComponentCornerRadius(radius: 3)),
      );
    });

    test('falls back to square corners for missing or invalid values', () {
      expect(
        ComponentCornerRadius.fromJson(null),
        equals(ComponentCornerRadius.zero),
      );
      expect(
        ComponentCornerRadius.fromJson(const {'radius': 'big'}),
        equals(ComponentCornerRadius.zero),
      );
      expect(
        ComponentCornerRadius.fromJson(const {'radius': -1}),
        equals(ComponentCornerRadius.zero),
      );
    });

    test('copyWith replaces the given fields', () {
      expect(
        ComponentCornerRadius.zero.copyWith(radius: 1),
        equals(const ComponentCornerRadius(radius: 1)),
      );
      expect(
        const ComponentCornerRadius(radius: 1).copyWith(),
        equals(const ComponentCornerRadius(radius: 1)),
      );
    });
  });
}
