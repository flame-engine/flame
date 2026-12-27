import 'dart:convert';
import 'dart:developer';

import 'package:flame/components.dart';
import 'package:flame/devtools.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/src/devtools/connectors/hot_reload_connector.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _MainGame() extends FlameGame;

class _PlanetGame() extends FlameGame;

class _Tapper() extends PositionComponent with TapCallbacks {
  this : super(size: Vector2.all(10));

  int taps = 0;

  @override
  void onTapUp(TapUpEvent event) => taps++;
}

DevToolsService get _service => DevToolsService.instance;

/// Shows the [games] next to each other, and pumps until they are attached.
Future<void> _show(WidgetTester tester, List<FlameGame> games) async {
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        children: [
          for (final game in games)
            SizedBox(
              key: ObjectKey(game),
              width: 100,
              height: 50,
              child: GameWidget(game: game),
            ),
        ],
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

/// Calls the service extension [name] for [game], like a request does.
Future<ServiceExtensionResponse> _call(
  FlameGame game,
  String name, [
  Map<String, String> parameters = const {},
]) {
  final extension = 'ext.flame_devtools.$name';
  final handler = _service.connectors
      .map((connector) => connector.gameExtensions[extension])
      .nonNulls
      .single;
  return handler(game, parameters);
}

Future<Map<String, dynamic>> _result(
  FlameGame game,
  String name, [
  Map<String, String> parameters = const {},
]) async {
  final response = await _call(game, name, parameters);
  expect(response.errorDetail, isNull);
  return json.decode(response.result!) as Map<String, dynamic>;
}

void main() {
  group('the observed game', () {
    testWidgets('falls back to a game that is still attached', (tester) async {
      final main = _MainGame();
      await _show(tester, [main]);
      final planet = _PlanetGame();
      await _show(tester, [main, planet]);
      expect(_service.game, same(planet));
      expect(_service.games, [main, planet]);

      await _show(tester, [main]);

      expect(planet.isAttached, isFalse);
      expect(_service.game, same(main));
      expect(_service.games, [main]);
      for (final connector in _service.connectors) {
        expect(connector.game, same(main));
      }
    });

    testWidgets('stays when another game is removed', (tester) async {
      final main = _MainGame();
      final planet = _PlanetGame();
      await _show(tester, [planet, main]);
      expect(_service.game, same(main));

      await _show(tester, [main]);

      expect(_service.game, same(main));
      expect(_service.games, [main]);
    });

    testWidgets('is kept when the last game is removed', (tester) async {
      final main = _MainGame();
      await _show(tester, [main]);

      await _show(tester, []);

      expect(_service.game, same(main));
      expect(_service.games, [main]);
    });

    testWidgets('is only replaced by a created game once that is attached', (
      tester,
    ) async {
      final main = _MainGame();
      await _show(tester, [main]);

      final planet = _PlanetGame();
      expect(_service.game, same(main));

      await _show(tester, [main, planet]);
      expect(_service.game, same(planet));
    });

    testWidgets('can be set to another attached game', (tester) async {
      final main = _MainGame();
      final planet = _PlanetGame();
      await _show(tester, [main, planet]);

      DevToolsService.initWithGame(main);
      expect(_service.game, same(main));

      await _show(tester, [planet]);
      expect(_service.game, same(planet));
    });

    testWidgets('stays when a game is attached again in the same frame', (
      tester,
    ) async {
      final key = GlobalKey();
      final main = _MainGame();
      final planet = _PlanetGame();
      Future<void> show({required bool moved}) async {
        final widget = SizedBox(
          key: key,
          width: 100,
          height: 50,
          child: GameWidget(game: main),
        );
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              children: [
                if (moved) Center(child: widget) else widget,
                SizedBox(
                  key: const ValueKey('planet'),
                  width: 100,
                  height: 50,
                  child: GameWidget(game: planet),
                ),
              ],
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
      }

      await show(moved: false);
      expect(_service.game, same(planet));

      await show(moved: true);

      expect(main.isAttached, isTrue);
      expect(_service.game, same(planet));
      expect(_service.games, [main, planet]);
    });
  });

  group('findGame', () {
    testWidgets('finds a game by its id or type', (tester) async {
      final main = _MainGame();
      final plain = FlameGame();
      await _show(tester, [main, plain]);

      expect(_service.findGame(null).game, same(plain));
      expect(_service.findGame('${main.hashCode}').game, same(main));
      expect(_service.findGame('_MainGame').game, same(main));
      expect(_service.findGame('FlameGame').game, same(plain));
      expect(_service.findGame('FlameGame<World>').game, same(plain));
    });

    testWidgets('lists the games when there is no single match', (
      tester,
    ) async {
      final main = _MainGame();
      final planets = [_PlanetGame(), _PlanetGame()];
      await _show(tester, [main, ...planets]);

      final unknown = _service.findGame('Other');
      expect(unknown.game, isNull);
      expect(unknown.error, contains('_MainGame (id: ${main.hashCode})'));

      final ambiguous = _service.findGame('_PlanetGame');
      expect(ambiguous.game, isNull);
      expect(ambiguous.error, isNot(contains('_MainGame')));
      for (final planet in planets) {
        expect(ambiguous.error, contains('(id: ${planet.hashCode})'));
      }
    });
  });

  group('service extensions', () {
    late _MainGame main;
    late _PlanetGame planet;

    /// Shows both games, where the planet is the observed one.
    Future<void> showBoth(WidgetTester tester) async {
      main = _MainGame();
      planet = _PlanetGame();
      await _show(tester, [main, planet]);
      expect(_service.game, same(planet));
    }

    testWidgets('getGames lists the games', (tester) async {
      await showBoth(tester);

      expect(await _result(planet, 'getGames'), {
        'games': [
          {
            'id': main.hashCode,
            'type': '_MainGame',
            'size': [100.0, 50.0],
            'attached': true,
            'current': false,
          },
          {
            'id': planet.hashCode,
            'type': '_PlanetGame',
            'size': [100.0, 50.0],
            'attached': true,
            'current': true,
          },
        ],
      });
    });

    testWidgets('getGames lists a game that is not attached', (tester) async {
      final game = _MainGame();

      final result = await _result(game, 'getGames');

      final description = (result['games'] as List).single as Map;
      expect(description['size'], isNull);
      expect(description['attached'], isFalse);
    });

    testWidgets('go to the game that is not the observed one', (tester) async {
      await showBoth(tester);
      final tapper = _Tapper();
      final text = TextComponent(text: 'a');
      main.addAll([tapper, text]);
      main.overlays.addEntry('Menu', (_, _) => const SizedBox());
      await tester.pump();
      await tester.pump();

      await _result(main, 'tap', {'x': '5', 'y': '5'});
      expect(tapper.taps, 1);

      await _result(main, 'setPaused', {'paused': 'true'});
      expect(main.isPaused, isTrue);
      expect(planet.isPaused, isFalse);
      expect(await _result(main, 'getPaused'), {'paused': true});
      await _result(main, 'step', {'step_time': '0.1'});

      await _result(main, 'setDebugMode', {'debug_mode': 'true'});
      expect(main.debugMode, isTrue);
      expect(planet.debugMode, isFalse);
      expect(
        await _result(main, 'getDebugMode'),
        {'id': main.hashCode, 'debug_mode': true},
      );

      final tree = await _result(main, 'getComponentTree');
      expect((tree['component_tree'] as Map)['id'], main.hashCode);
      final count = await _result(main, 'getComponentCount');
      expect(
        count['component_count'],
        main.descendants().length,
      );

      expect(
        await _result(main, 'getOverlays'),
        {
          'overlays': ['Menu'],
          'active': <String>[],
        },
      );
      await _result(main, 'setOverlay', {'overlay': 'Menu', 'active': 'true'});
      expect(main.overlays.isActive('Menu'), isTrue);
      await _result(main, 'navigateToOverlay', {'overlay': 'Menu'});

      final id = '${text.hashCode}';
      for (final (name, parameters) in [
        ('getComponentInfo', <String, String>{}),
        ('getDebugMode', <String, String>{}),
        ('setDebugMode', {'debug_mode': 'true'}),
        ('getComponentCanvasPosition', <String, String>{}),
        ('getPositionComponentAttributes', <String, String>{}),
        ('setPositionComponentAttributes', {'attribute': 'x', 'value': '1'}),
        ('getComponentInspectors', <String, String>{}),
        ('setComponentText', {'text': 'b'}),
      ]) {
        final result = await _result(main, name, {'id': id, ...parameters});
        expect(result['id'], text.hashCode, reason: name);
      }
      expect(text.text, 'b');
    });

    testWidgets('name the game in the errors', (tester) async {
      await showBoth(tester);

      final tap = await _call(planet, 'tap', {'x': '5', 'y': '5'});
      expect(
        tap.errorDetail,
        startsWith('_PlanetGame (id: ${planet.hashCode}): The game has no '),
      );
      expect(tap.errorCode, ServiceExtensionResponse.invalidParams);

      final info = await _call(main, 'getComponentInfo', {'id': '-1'});
      expect(
        info.errorDetail,
        '_MainGame (id: ${main.hashCode}): No component with the id -1 was '
        'found.',
      );
    });

    testWidgets('merge into the game that the tree was requested for', (
      tester,
    ) async {
      await showBoth(tester);

      final tree = await _result(main, 'getHotReloadTree');

      expect(((tree['nodes'] as List).first as Map)['type'], '_MainGame');
      expect(HotReloadConnector.component('live', 0), same(main));

      // Another game that is shown meanwhile doesn't interrupt the merge.
      planet = _PlanetGame();
      await _show(tester, [main, planet]);
      expect(_service.game, same(planet));
      expect(HotReloadConnector.component('live', 0), same(main));

      HotReloadConnector.disposeShadows();
      HotReloadConnector.describeLive();
      expect(HotReloadConnector.component('live', 0), same(planet));
    });
  });
}
