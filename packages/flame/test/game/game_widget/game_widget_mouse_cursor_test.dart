import 'package:flame/game.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Finder byMouseCursor(MouseCursor cursor) {
    return find.byWidgetPredicate(
      (widget) => widget is MouseRegion && widget.cursor == cursor,
    );
  }

  group('GameWidget - MouseCursor', () {
    testWidgets('renders with the initial cursor', (tester) async {
      await tester.pumpWidget(
        FlameTestApp(
          child: GameWidget(
            game: FlameGame(),
            mouseCursor: SystemMouseCursors.grab,
          ),
        ),
      );

      expect(
        byMouseCursor(SystemMouseCursors.grab),
        findsOneWidget,
      );
    });

    testWidgets('can change the cursor', (tester) async {
      final game = FlameGame();

      await tester.pumpWidget(
        FlameTestApp(
          child: GameWidget(
            game: game,
            mouseCursor: SystemMouseCursors.grab,
          ),
        ),
      );
      await tester.pump();
      expect(game.isAttached, true);

      // Making sure this cursor isn't showing yet
      expect(byMouseCursor(SystemMouseCursors.copy), findsNothing);

      game.mouseCursor = SystemMouseCursors.copy;
      await tester.pump();

      expect(
        byMouseCursor(SystemMouseCursors.copy),
        findsOneWidget,
      );
    });

    testWidgets(
      'keeps the cursor set by the game when GameWidget is rebuilt',
      (tester) async {
        final game = FlameGame();
        Widget buildGameWidget() => FlameTestApp(
          child: GameWidget(
            game: game,
            mouseCursor: SystemMouseCursors.grab,
          ),
        );

        await tester.pumpWidget(buildGameWidget());
        await tester.pump();

        game.mouseCursor = SystemMouseCursors.copy;
        await tester.pump();
        expect(byMouseCursor(SystemMouseCursors.copy), findsOneWidget);

        // A rebuilding parent creates a new GameWidget for the same game.
        await tester.pumpWidget(buildGameWidget());
        await tester.pump();
        expect(game.mouseCursor, SystemMouseCursors.copy);
        expect(byMouseCursor(SystemMouseCursors.copy), findsOneWidget);
      },
    );

    testWidgets(
      'takes a different cursor from the rebuilt GameWidget',
      (tester) async {
        final game = FlameGame();
        Widget buildGameWidget(MouseCursor cursor) => FlameTestApp(
          child: GameWidget(game: game, mouseCursor: cursor),
        );

        await tester.pumpWidget(buildGameWidget(SystemMouseCursors.grab));
        await tester.pump();

        await tester.pumpWidget(buildGameWidget(SystemMouseCursors.copy));
        await tester.pump();
        expect(game.mouseCursor, SystemMouseCursors.copy);
        expect(byMouseCursor(SystemMouseCursors.copy), findsOneWidget);
      },
    );

    testWidgets(
      'gives the cursor to a game replacing the previous one',
      (tester) async {
        Widget buildGameWidget(FlameGame game) => FlameTestApp(
          child: GameWidget(game: game, mouseCursor: SystemMouseCursors.grab),
        );

        await tester.pumpWidget(buildGameWidget(FlameGame()));
        await tester.pump();

        final secondGame = FlameGame();
        await tester.pumpWidget(buildGameWidget(secondGame));
        await tester.pump();
        expect(secondGame.mouseCursor, SystemMouseCursors.grab);
        expect(byMouseCursor(SystemMouseCursors.grab), findsOneWidget);
      },
    );

    testWidgets(
      'can set mouseCursor during onLoad',
      (tester) async {
        final game = _GameWithMouseCursorSetDuringOnLoad();
        await tester.pumpWidget(
          GameWidget(game: game),
        );
        await tester.pump();
        expect(
          byMouseCursor(SystemMouseCursors.alias),
          findsOneWidget,
        );
      },
    );
  });
}

class _GameWithMouseCursorSetDuringOnLoad() extends FlameGame {
  @override
  Future<void>? onLoad() {
    mouseCursor = SystemMouseCursors.alias;
    return null;
  }
}
