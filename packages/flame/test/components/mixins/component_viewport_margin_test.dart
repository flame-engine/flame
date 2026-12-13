import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ComponentViewportMargin', () {
    testWithGame(
      'margin should stay same after GameResize',
      _TestGame.new,
      (game) async {
        final initialGameSize = Vector2.all(100);
        final componentSize = Vector2.all(10);
        const margin = HudMargin(bottom: 10, right: 10);

        final component = _ComponentWithViewportMargin()
          ..size = componentSize
          ..margin = margin;

        game.onGameResize(initialGameSize);

        await game.ensureAdd(component);

        final initialMargin = component.margin;

        game.onGameResize(initialGameSize * 2);

        final marginAfterGameResize = component.margin;

        final actualNewPosition = component.position.toOffset();

        final expectedNewPosition =
            game.size.toOffset() -
            const Offset(10, 10) -
            componentSize.toOffset();

        expect(initialMargin, equals(marginAfterGameResize));

        expect(actualNewPosition, equals(expectedNewPosition));
      },
    );

    testWithFlameGame(
      'follows the parent width when it is changed in place',
      (game) async {
        final parent = PositionComponent(size: Vector2.all(100));
        final component = _ComponentWithViewportMargin()
          ..size = Vector2.all(10)
          ..margin = const HudMargin(right: 10, bottom: 20);
        await game.ensureAdd(parent);
        await parent.ensureAdd(component);
        expect(component.position, closeToVector(Vector2(80, 70)));

        parent.width = 200;

        expect(component.position, closeToVector(Vector2(180, 70)));
      },
    );

    testWithFlameGame(
      'follows the parent size when it is set with setValues',
      (game) async {
        final parent = PositionComponent(size: Vector2.all(100));
        final component = _ComponentWithViewportMargin()
          ..size = Vector2.all(10)
          ..margin = const HudMargin(right: 10, bottom: 20);
        await game.ensureAdd(parent);
        await parent.ensureAdd(component);

        parent.size.setValues(300, 400);

        expect(component.position, closeToVector(Vector2(280, 370)));
      },
    );

    testWithFlameGame(
      'stops following the parent size after it is removed',
      (game) async {
        final parent = PositionComponent(size: Vector2.all(100));
        final component = _ComponentWithViewportMargin()
          ..size = Vector2.all(10)
          ..margin = const HudMargin(right: 10, bottom: 20);
        await game.ensureAdd(parent);
        await parent.ensureAdd(component);

        component.removeFromParent();
        await game.ready();
        parent.width = 200;

        expect(component.position, closeToVector(Vector2(80, 70)));
      },
    );

    testWithFlameGame(
      'only follows the size of the new parent after being moved',
      (game) async {
        final oldParent = PositionComponent(size: Vector2.all(100));
        final newParent = PositionComponent(size: Vector2.all(50));
        final component = _ComponentWithViewportMargin()
          ..size = Vector2.all(10)
          ..margin = const HudMargin(right: 10, bottom: 20);
        await game.ensureAddAll([oldParent, newParent]);
        await oldParent.ensureAdd(component);

        component.parent = newParent;
        await game.ready();
        expect(component.position, closeToVector(Vector2(30, 20)));

        oldParent.width = 500;
        expect(component.position, closeToVector(Vector2(30, 20)));

        newParent.width = 60;
        expect(component.position, closeToVector(Vector2(40, 20)));
      },
    );
  });
}

class _TestGame() extends FlameGame<World>;

class _ComponentWithViewportMargin()
    extends PositionComponent
    with HasGameRef<_TestGame>, ComponentViewportMargin;
