import 'package:flame/components.dart';
import 'package:flame/input.dart';
import 'package:flame_test/flame_test.dart';
import 'package:test/test.dart';

void main() {
  group('HudMarginComponent test', () {
    testWithFlameGame(
      'position set from margin should change onGameResize',
      (game) async {
        final marginComponent = HudMarginComponent(
          margin: const HudMargin(right: 10, bottom: 20),
          size: Vector2.all(20),
        );
        await game.ensureAdd(marginComponent);
        // The position should be (770, 560) since the game size is (800, 600)
        // and the component has its anchor in the top left corner (which then
        // is were the margin will be calculated from).
        // (800, 600) - size(20, 20) - position(10, 20) = (770, 560)
        expect(marginComponent.position, closeToVector(Vector2(770, 560)));
        game.onGameResize(Vector2.all(1000));
        game.update(0);
        // After resizing the game, the component should still be 30 pixels from
        // the right edge and 40 pixels from the bottom.
        expect(marginComponent.position, closeToVector(Vector2(970, 960)));
        // After the size of the component is changed the position is also
        // changed.
        marginComponent.size.add(Vector2.all(10));
        expect(marginComponent.position, closeToVector(Vector2(960, 950)));
      },
    );

    testWithFlameGame(
      'position is still correct after a game resize',
      (game) async {
        final marginComponent = HudMarginComponent(
          margin: const HudMargin(right: 10, bottom: 20),
          size: Vector2.all(20),
        );

        await game.camera.viewport.ensureAdd(marginComponent);
        // The position should be (770, 560) since the game size is (800, 600)
        // and the component has its anchor in the top left corner (which then
        // is were the margin will be calculated from).
        // (800, 600) - size(20, 20) - position(10, 20) = (770, 560)
        expect(marginComponent.position, closeToVector(Vector2(770, 560)));
        game.update(0);
        game.onGameResize(Vector2.all(500));
        game.update(0);
        expect(marginComponent.position, closeToVector(Vector2(470, 460)));
      },
    );

    testWithFlameGame(
      'margin of zero to the left and top edges is kept after a game resize',
      (game) async {
        final marginComponent = HudMarginComponent(
          margin: const HudMargin(left: 0, top: 0),
          size: Vector2(50, 20),
          anchor: Anchor.center,
        );

        await game.camera.viewport.ensureAdd(marginComponent);
        expect(marginComponent.position, closeToVector(Vector2(25, 10)));
        game.onGameResize(Vector2(1000, 700));
        expect(marginComponent.position, closeToVector(Vector2(25, 10)));
      },
    );

    testWithFlameGame(
      'position without a margin is kept after a game resize',
      (game) async {
        final marginComponent = HudMarginComponent(
          position: Vector2.zero(),
          size: Vector2(50, 20),
        );

        await game.camera.viewport.ensureAdd(marginComponent);
        game.onGameResize(Vector2(1000, 700));
        expect(marginComponent.position, closeToVector(Vector2.zero()));
        game.onGameResize(Vector2(400, 300));
        expect(marginComponent.position, closeToVector(Vector2.zero()));
        expect(marginComponent.margin, isNull);
      },
    );

    testWithFlameGame(
      'axis without a margin keeps its position',
      (game) async {
        final marginComponent = HudMarginComponent(
          margin: const HudMargin(bottom: 10),
          position: Vector2(100, 0),
          size: Vector2.all(20),
        );

        await game.camera.viewport.ensureAdd(marginComponent);
        expect(marginComponent.position, closeToVector(Vector2(100, 570)));
        game.onGameResize(Vector2(1000, 700));
        expect(marginComponent.position, closeToVector(Vector2(100, 670)));
      },
    );

    testWithFlameGame(
      'changing the margin moves the component',
      (game) async {
        final marginComponent = HudMarginComponent(
          margin: const HudMargin(right: 10, bottom: 20),
          size: Vector2.all(20),
        );

        await game.camera.viewport.ensureAdd(marginComponent);
        marginComponent.margin = const HudMargin(left: 10, top: 20);
        expect(marginComponent.position, closeToVector(Vector2(10, 20)));
      },
    );

    testWithFlameGame(
      'stops following its size after being removed',
      (game) async {
        final marginComponent = HudMarginComponent(
          margin: const HudMargin(right: 10, bottom: 20),
          size: Vector2.all(20),
        );

        await game.camera.viewport.ensureAdd(marginComponent);
        game.camera.viewport.remove(marginComponent);
        await game.ready();
        final position = marginComponent.position.clone();
        marginComponent.size.add(Vector2.all(10));
        expect(marginComponent.position, closeToVector(position));
      },
    );

    test('only allows one side per axis', () {
      expect(() => HudMargin(left: 1, right: 1), failsAssert());
      expect(() => HudMargin(top: 1, bottom: 1), failsAssert());
    });

    testWithFlameGame(
      'position is still correct after parent resize and CameraComponent zoom',
      (game) async {
        final world = World();
        final cameraComponent = CameraComponent(world: world);
        game.ensureAddAll([world, cameraComponent]);

        final parent = PositionComponent(
          position: Vector2(10, 20),
          size: Vector2(50, 40),
        );
        await world.ensureAdd(parent);

        final marginComponent = HudMarginComponent(
          margin: const HudMargin(right: 10, bottom: 20),
          size: Vector2.all(20),
        );

        await parent.ensureAdd(marginComponent);
        expect(marginComponent.position, closeToVector(Vector2(20, 00)));
        parent.size = Vector2.all(500);
        expect(marginComponent.position, closeToVector(Vector2(470, 460)));
        cameraComponent.viewfinder.zoom = 2.0;
        game.update(0);
        expect(marginComponent.position, closeToVector(Vector2(470, 460)));
      },
    );
  });
}
