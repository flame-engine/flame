import 'package:flame/components.dart';
import 'package:flame/experimental.dart';
import 'package:flame/src/image_composition.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter/rendering.dart';
import 'package:test/test.dart';

void main() {
  group('PaddingComponent', () {
    testWithFlameGame('properly sizes self and positions child', (game) async {
      const padding = EdgeInsets.all(16);
      final circle = CircleComponent(radius: 20);
      final paddingComponent = PaddingComponent(
        padding: padding,
        child: circle,
      );
      await game.ensureAdd(paddingComponent);
      expect(
        paddingComponent.size,
        Vector2(
          circle.size.x + padding.horizontal,
          circle.size.y + padding.vertical,
        ),
      );
      expect(
        paddingComponent.child?.topLeftPosition,
        padding.topLeft.toVector2(),
      );
    });
    testWithFlameGame('positions a child with a centered anchor', (
      game,
    ) async {
      const padding = EdgeInsets.all(16);
      final rectangle = RectangleComponent(
        size: Vector2(40, 20),
        anchor: Anchor.center,
      );
      final paddingComponent = PaddingComponent(
        padding: padding,
        child: rectangle,
      );
      await game.ensureAdd(paddingComponent);
      expect(rectangle.topLeftPosition, padding.topLeft.toVector2());
    });
    testWithFlameGame('properly sizes self and positions after child is set', (
      game,
    ) async {
      const padding = EdgeInsets.all(16);
      final circle = CircleComponent(radius: 20);
      final paddingComponent = PaddingComponent(
        padding: padding,
      );
      await game.ensureAdd(paddingComponent);
      expect(
        paddingComponent.size,
        Vector2(
          padding.horizontal,
          padding.vertical,
        ),
      );
      paddingComponent.child = circle;
      await game.ready();
      expect(
        paddingComponent.size,
        Vector2(
          circle.size.x + padding.horizontal,
          circle.size.y + padding.vertical,
        ),
      );
      expect(
        paddingComponent.child?.topLeftPosition,
        padding.topLeft.toVector2(),
      );
    });
    testWithFlameGame(
      'properly sizes self and positions after padding is set',
      (game) async {
        final circle = CircleComponent(radius: 20);
        final paddingComponent = PaddingComponent(child: circle);
        await game.ensureAdd(paddingComponent);
        expect(
          paddingComponent.size,
          circle.size,
        );
        const padding = EdgeInsets.symmetric(
          vertical: 16,
          horizontal: 24,
        );
        paddingComponent.padding = padding;
        expect(
          paddingComponent.size,
          Vector2(
            circle.size.x + padding.horizontal,
            circle.size.y + padding.vertical,
          ),
        );
        expect(
          paddingComponent.child?.topLeftPosition,
          padding.topLeft.toVector2(),
        );
      },
    );
    testWithFlameGame(
      'properly sets child size when inflateChild is true',
      (game) async {
        final rectangle = RectangleComponent();
        const padding = EdgeInsets.symmetric(
          vertical: 16,
          horizontal: 24,
        );
        final paddingComponent = PaddingComponent(
          padding: padding,
          size: Vector2(100, 200),
          inflateChild: true,
          child: rectangle,
        );
        await game.ensureAdd(paddingComponent);
        expect(
          rectangle.size,
          Vector2(100 - padding.horizontal, 200 - padding.vertical),
        );
      },
    );
  });
}
