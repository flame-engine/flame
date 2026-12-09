// Checks RasterizerPolygonsComponent, in flutter_tester, with
// vector_rasterizer's canvas renderer. From this package's folder:
//   flutter test test/polygons_component_test.dart
//
// The component draws its polygons into the game's runs, with its paint as a
// layer, as a RasterizerPathComponent without paint layers does. Its size is
// the size of the polygons' bounds, also when they're set. Components made
// with the same polygons share an import, and removing them, or their game,
// frees it. Outside a game with HasVectorRasterizer, the component draws the
// polygons' path with drawPath. It ignores paint layers, with a warning.

import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame_vector_rasterizer/flame_vector_rasterizer.dart';
import 'package:flame_vector_rasterizer/src/shared_scenes.dart'
    show debugRetiredCount;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';

const _size = 40;

const _red = Color(0xffff0000);
const _blue = Color(0xff0000ff);

// Two 10 × 10 squares side by side, from 5, 0 to 25, 10.
final _squares = VectorRasterizerPolygons(
  Float32List.fromList([
    5,
    0,
    15,
    0,
    15,
    10,
    5,
    10,
    15,
    0,
    25,
    0,
    25,
    10,
    15,
    10,
  ]),
  Int32List.fromList([4, 4]),
);

class _Game() extends FlameGame with HasVectorRasterizer;

/// Returns a game [_size] wide whose world has [components], as
/// path_component_test.dart does.
Future<FlameGame> _game(List<Component> components, {bool ready = true}) async {
  final game = (ready ? _Game() : FlameGame())
    ..onGameResize(Vector2.all(_size.toDouble()));
  // Removing a game twice is harmless, so tests can still remove theirs.
  addTearDown(game.onRemove);
  await game.start();
  game.world.addAll(components);
  await game.ready();
  if (game is HasVectorRasterizer) {
    await game.rasterizerReady;
  }
  return game;
}

/// Returns [game]'s frame, as RGBA.
Future<Uint8List> _render(FlameGame game) async {
  final recorder = PictureRecorder();
  game.render(Canvas(recorder));
  final image = await recorder.endRecording().toImage(_size, _size);
  final data = await image.toByteData();
  image.dispose();
  return data!.buffer.asUint8List();
}

/// Returns the pixel at [x], [y] of [pixels], as RGBA.
List<int> _pixel(Uint8List pixels, int x, int y) {
  final i = 4 * (y * _size + x);
  return pixels.sublist(i, i + 4);
}

/// Returns the squares, centred at the world's origin, filled with [color].
RasterizerPolygonsComponent _polygons({
  Color color = _red,
  bool separate = false,
}) => RasterizerPolygonsComponent(
  polygons: _squares,
  anchor: Anchor.center,
  paint: Paint()..color = color,
  separate: separate,
);

void main() {
  test("it draws its polygons into the game's runs, and its size is their "
      "bounds' size", () async {
    final polygons = _polygons();
    expect(polygons.size, Vector2(20, 10));
    final game = await _game([polygons]);
    final pixels = await _render(game);
    // The squares span 10 to 30 across and 15 to 25 down.
    expect(_pixel(pixels, 12, 20), [255, 0, 0, 255]);
    expect(_pixel(pixels, 28, 20), [255, 0, 0, 255]);
    expect(_pixel(pixels, 8, 20), [0, 0, 0, 0]);
    expect(_pixel(pixels, 20, 12), [0, 0, 0, 0]);
    expect((game as HasVectorRasterizer).rasterizerFrame!.runs, hasLength(1));
    expect(
      polygons.debugScene!.backend,
      game.rasterizer!.backend,
    );
    expect(polygons.debugScene!.pathCount, 1);
    game.onRemove();
  });

  test('it ignores paint layers, and warns once per game', () async {
    final messages = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => messages.add(message);
    addTearDown(() => debugPrint = print);
    List<Component> layered() => [
      for (var i = 0; i < 2; i++)
        _polygons()..paintLayers = [Paint()..color = _blue],
    ];
    Iterable<String?> warnings() =>
        messages.where((m) => m!.contains('ignores its paint layers'));
    final game = await _game(layered());
    await _render(game);
    final pixels = await _render(game);
    expect(_pixel(pixels, 12, 20), [255, 0, 0, 255]);
    expect(warnings(), hasLength(1));
    game.onRemove();
    final other = await _game(layered());
    await _render(other);
    await _render(other);
    expect(warnings(), hasLength(2));
    other.onRemove();
  });

  test('components made with the same polygons share an import, unless '
      'their separate settings differ', () async {
    final first = _polygons();
    final second = _polygons();
    final separate = _polygons(separate: true);
    final game = await _game([first, second, separate]);
    await _render(game);
    expect(second.debugScene, same(first.debugScene));
    expect(separate.debugScene, isNot(same(first.debugScene)));
    game.onRemove();
  });

  test('its opacity applies to its import, and a new color makes it import '
      'the polygons again', () async {
    final polygons = _polygons();
    final game = await _game([polygons]);
    await _render(game);
    final scene = polygons.debugScene;
    polygons.opacity = 0.5;
    var pixels = await _render(game);
    // Premultiplied.
    expect(_pixel(pixels, 12, 20), [128, 0, 0, 128]);
    expect(polygons.debugScene, same(scene));
    polygons.paint.color = _blue;
    pixels = await _render(game);
    expect(_pixel(pixels, 12, 20), [0, 0, 255, 255]);
    expect(polygons.debugScene, isNot(same(scene)));
    game.onRemove();
  });

  test('setting other polygons resizes it and imports them, and frees the '
      "previous import at the game's update", () async {
    final component = _polygons();
    final game = await _game([component]);
    await _render(game);
    final scene = component.debugScene;
    // One 10 × 10 square.
    component.polygons = VectorRasterizerPolygons(
      Float32List.fromList([0, 0, 10, 0, 10, 10, 0, 10]),
      Int32List.fromList([4]),
    );
    expect(component.size, Vector2.all(10));
    final pixels = await _render(game);
    // The square spans 15 to 25 both ways.
    expect(_pixel(pixels, 12, 20), [0, 0, 0, 0]);
    expect(_pixel(pixels, 20, 20), [255, 0, 0, 255]);
    expect(component.debugScene, isNot(same(scene)));
    expect(debugRetiredCount(game), 1);
    game.update(0);
    expect(debugRetiredCount(game), 0);
    game.onRemove();
  });

  test('moved to another parent, it keeps its import, and removed, it '
      "frees it at the game's update, or when the game is removed", () async {
    final moved = _polygons();
    final holder = PositionComponent();
    var game = await _game([moved, holder]);
    await _render(game);
    final scene = moved.debugScene;
    expect(scene, isNotNull);
    moved.parent = holder;
    game.update(0);
    expect(moved.parent, holder);
    expect(moved.isMounted, isTrue);
    await _render(game);
    expect(moved.debugScene, same(scene));
    // Removed for good, it frees its import, so another component drawn as
    // it was imports again.
    moved.removeFromParent();
    game.update(0);
    final again = _polygons();
    game.world.add(again);
    game.update(0);
    await _render(game);
    final second = again.debugScene;
    expect(second, isNotNull);
    expect(second, isNot(same(scene)));
    // Removed, and its game removed before the game's next update.
    again.removeFromParent();
    game.processLifecycleEvents();
    expect(again.isMounted, isFalse);
    game.onRemove();
    final third = _polygons();
    game = await _game([third]);
    await _render(game);
    expect(third.debugScene, isNotNull);
    expect(third.debugScene, isNot(same(second)));
    game.onRemove();
  });

  test("its removal, or its game's, frees its import", () async {
    final removed = _polygons();
    final kept = _polygons(color: _blue);
    var game = await _game([removed, kept]);
    await _render(game);
    final scene = removed.debugScene;
    final keptScene = kept.debugScene;
    expect(scene, isNotNull);
    removed.removeFromParent();
    game.update(0);
    expect(kept.debugScene, same(keptScene));
    // Freed, so another component drawn as the removed one imports again.
    final again = _polygons();
    game.world.add(again);
    game.update(0);
    await _render(game);
    expect(again.debugScene, isNotNull);
    expect(again.debugScene, isNot(same(scene)));
    game.onRemove();
    final blue = _polygons(color: _blue);
    game = await _game([blue]);
    await _render(game);
    expect(blue.debugScene, isNotNull);
    expect(blue.debugScene, isNot(same(keptScene)));
    game.onRemove();
  });

  test(
    'outside a game with HasVectorRasterizer, it draws with drawPath',
    () async {
      final polygons = _polygons();
      final game = await _game([polygons], ready: false);
      final pixels = await _render(game);
      expect(_pixel(pixels, 12, 20), [255, 0, 0, 255]);
      expect(_pixel(pixels, 8, 20), [0, 0, 0, 0]);
      expect(polygons.debugScene, isNull);
    },
  );

  test('throws for a maxSize that is not positive', () {
    for (final maxSize in [0.0, -1.0, double.nan, double.infinity]) {
      expect(
        () => RasterizerPolygonsComponent(polygons: _squares, maxSize: maxSize),
        throwsArgumentError,
      );
    }
  });
}
