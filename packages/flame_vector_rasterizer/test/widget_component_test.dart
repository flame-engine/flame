// Checks RasterizerWidgetComponent, in flutter_tester. From this package's
// folder:
//   flutter test test/widget_component_test.dart
//
// Once a game's renderer is ready, its components draw into a
// VectorRasterizerCanvas. A Flame WidgetComponent then paints nothing, because
// Flame paints widgets only into the game's own canvas. A
// RasterizerWidgetComponent ends the current run and paints its widget there,
// between the components below and above it, so the widget still gets taps. A
// plain WidgetComponent in such a game prints a warning.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame_vector_rasterizer/flame_vector_rasterizer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// A red square filling its 10 × 10 SVG.
final _square = Uint8List.fromList(
  utf8.encode(
    '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"> '
    '<rect width="10" height="10" fill="#ff0000"/></svg>',
  ),
);

class _Game() extends FlameGame with HasVectorRasterizer;

void main() {
  testWidgets('a RasterizerWidgetComponent paints and gets taps between '
      'vector content, and a WidgetComponent paints nothing', (tester) async {
    final svg = RasterizerSvg.fromBytes(_square);
    var taps = 0;
    var plainTaps = 0;
    Widget box(VoidCallback onTap) => GestureDetector(
      onTap: onTap,
      child: const ColoredBox(color: Color(0xff0000ff)),
    );
    final widget = RasterizerWidgetComponent(
      widget: box(() => taps++),
      position: Vector2.all(100),
      size: Vector2.all(50),
    );
    final plain = WidgetComponent(
      widget: box(() => plainTaps++),
      position: Vector2(300, 100),
      size: Vector2.all(50),
    );
    final game = _Game();
    game.addAll([
      RasterizerSvgComponent(svg: svg, size: Vector2.all(10)),
      widget..priority = 1,
      plain..priority = 1,
      RasterizerSvgComponent(
        svg: svg,
        position: Vector2.all(20),
        size: Vector2.all(10),
      )..priority = 2,
    ]);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: GameWidget(game: game),
      ),
    );
    await tester.runAsync(() => game.rasterizerReady);
    await tester.pump();
    await tester.pump();
    expect(game.rasterizer, isNotNull);
    // The widget splits the run of the two SVGs in two.
    expect(game.rasterizerFrame?.runs, hasLength(2));
    expect(game.renderBox.paintedWidgetComponents, [widget]);
    expect(widget.isPainted, isTrue);
    expect(plain.isPainted, isFalse);
    await tester.tapAt(const Offset(125, 125));
    await tester.tapAt(const Offset(325, 125));
    expect(taps, 1);
    expect(plainTaps, 0);
    await tester.pumpWidget(const SizedBox());
    svg.dispose();
  });

  testWidgets('a RasterizerWidgetComponent paints and gets taps in a game '
      'with HasVectorRasterizer nested in another one', (tester) async {
    var taps = 0;
    final widget = RasterizerWidgetComponent(
      widget: GestureDetector(
        onTap: () => taps++,
        child: const ColoredBox(color: Color(0xff0000ff)),
      ),
      position: Vector2.all(100),
      size: Vector2.all(50),
    );
    final inner = _Game()..add(widget);
    final outer = _Game()..add(inner);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: GameWidget(game: outer),
      ),
    );
    await tester.runAsync(
      () => Future.wait([outer.rasterizerReady, inner.rasterizerReady]),
    );
    await tester.pump();
    await tester.pump();
    expect(outer.rasterizer, isNotNull);
    expect(inner.rasterizer, isNotNull);
    expect(widget.isPainted, isTrue);
    await tester.tapAt(const Offset(125, 125));
    expect(taps, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a plain WidgetComponent warns once, and a '
      'RasterizerWidgetComponent not at all', (tester) async {
    final messages = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => messages.add(message);
    addTearDown(() => debugPrint = print);
    Iterable<String?> warnings() =>
        messages.where((m) => m!.contains('WidgetComponent paints nothing'));
    final game = _Game();
    game.add(RasterizerWidgetComponent(widget: const SizedBox()));
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: GameWidget(game: game),
      ),
    );
    await tester.pump();
    expect(warnings(), isEmpty);
    game.addAll([
      WidgetComponent(widget: const SizedBox()),
      WidgetComponent(widget: const SizedBox()),
    ]);
    await tester.pump();
    await tester.pump();
    expect(warnings(), hasLength(1));
    await tester.pumpWidget(const SizedBox());
  });
}
