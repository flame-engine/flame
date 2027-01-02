import 'dart:developer';

import 'package:flame/components.dart' hide Notifier;
import 'package:flame/game.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final numberProvider = Provider.autoDispose((ref) {
  return 1;
});

class Counter() extends Notifier<int> {
  @override
  int build() => 0;

  void increment() => state++;
}

final firstCounterProvider = NotifierProvider<Counter, int>(Counter.new);
final secondCounterProvider = NotifierProvider<Counter, int>(Counter.new);

class MyGame() extends FlameGame with RiverpodGameMixin;

class MyGameWithRefAccess() extends FlameGame with RiverpodGameMixin {
  @override
  void onMount() {
    addToGameWidgetBuild(() {
      ref.watch(numberProvider);
    });
    super.onMount();
  }
}

class EmptyComponent() extends Component with RiverpodComponentMixin {
  @override
  void onLoad() {
    super.onLoad();
    addToGameWidgetBuild(() {
      // do nothing
    });
  }
}

class WatchingComponent() extends Component with RiverpodComponentMixin {
  @override
  void onLoad() {
    super.onLoad();
    addToGameWidgetBuild(() {
      ref.watch(numberProvider);
    });
  }
}

class CountingComponent() extends Component with RiverpodComponentMixin {
  int builds = 0;

  @override
  void onLoad() {
    super.onLoad();
    addToGameWidgetBuild(() {
      builds++;
      ref.watch(firstCounterProvider);
      ref.watch(secondCounterProvider);
    });
  }
}

/// Mounts a [RiverpodAwareGameWidget], removes it again and returns a weak
/// reference to its game.
Future<WeakReference<Game>> mountAndRemoveGame(WidgetTester tester) async {
  final game = MyGame();
  final key = GlobalKey<RiverpodAwareGameWidgetState>();
  await tester.pumpWidget(
    ProviderScope(
      child: FlameTestApp(
        child: RiverpodAwareGameWidget(game: game, key: key),
      ),
    ),
  );
  await tester.pump(Duration.zero);
  await tester.pumpWidget(const SizedBox());
  return WeakReference(game);
}

/// Allocates memory until the garbage collector has run twice.
Future<void> collectGarbage() async {
  final barrier = reachabilityBarrier;
  final storage = <List<int>>[];
  final stopwatch = Stopwatch()..start();
  while (reachabilityBarrier < barrier + 2) {
    if (stopwatch.elapsed > const Duration(seconds: 20)) {
      throw StateError('The garbage collector did not run.');
    }
    await Future<void>.delayed(Duration.zero);
    storage.add(List.generate(30000, (i) => i));
    if (storage.length > 100) {
      storage.removeAt(0);
    }
  }
}

void main() {
  testWidgets(
    'Test registration and de-registration of GameWidget build callbacks',
    (widgetTester) async {
      final game = MyGame();
      final component = EmptyComponent();
      final key = GlobalKey<RiverpodAwareGameWidgetState>();

      await widgetTester.pumpWidget(
        ProviderScope(
          child: FlameTestApp(
            child: RiverpodAwareGameWidget(
              game: game,
              key: key,
            ),
          ),
        ),
      );
      await widgetTester.pump(const Duration(seconds: 5));

      expect(game.hasBuildCallbacks, false);

      // Add the custom component
      game.add(component);

      // Expect the game is ready to play
      expect(game.isAttached, true);
      expect(game.isMounted, true);
      expect(game.isLoaded, true);

      // Pump to ensure the custom component's lifecycle events are handled
      await widgetTester.pump(const Duration(seconds: 1));

      // Expect the component has added a callback for the game widget's build
      // method.
      expect(game.hasBuildCallbacks, true);

      // Remove the custom component.
      game.remove(component);

      // Pump to ensure the component has been removed.
      await widgetTester.pump(Duration.zero);

      // When the component is removed there should be no onBuild callbacks
      // remaining.
      expect(game.hasBuildCallbacks, false);

      // When the component is removed, there should be no game reference on the
      // component.
      expect(component.ref.game == null, true);
    },
  );

  testWidgets('Test registration and de-registration of Provider listeners', (
    widgetTester,
  ) async {
    final game = MyGame();
    final component = WatchingComponent();
    final key = GlobalKey<RiverpodAwareGameWidgetState>();

    await widgetTester.pumpWidget(
      ProviderScope(
        child: FlameTestApp(
          child: RiverpodAwareGameWidget(
            game: game,
            key: key,
          ),
        ),
      ),
    );
    await widgetTester.pump(const Duration(seconds: 5));

    // Expect that the GameWidget is not initially listening to
    // numberProvider
    expect(key.currentState?.exists(numberProvider), false);

    // Add the custom component
    game.add(component);

    // Expect the game is ready to play
    expect(game.isAttached, true);
    expect(game.isMounted, true);
    expect(game.isLoaded, true);

    // Pump to ensure the custom component's lifecycle events are handled
    await widgetTester.pump(Duration.zero);

    // Expect that the GameWidget is now listening to
    // numberProvider as the watching component has been added.
    expect(key.currentState?.exists(numberProvider), true);

    // Remove the custom component from the game.
    game.remove(component);

    // Pump to ensure the component has been removed.
    await widgetTester.pump(Duration.zero);

    // Expect the component has been removed from the game.
    expect(component.isRemoved, true);

    // Pump to ensure the listener has been cancelled by ProviderScope.
    await widgetTester.pump(const Duration(seconds: 5));

    // Expect that the GameWidget is no longer listening to
    // numberProvider as the watching component has been removed.
    expect(key.currentState?.exists(numberProvider), false);
  });

  testWidgets(
    'Test registration and de-registration of Game Provider listeners',
    (widgetTester) async {
      final game = MyGameWithRefAccess();
      final key = GlobalKey<RiverpodAwareGameWidgetState>();

      await widgetTester.pumpWidget(
        ProviderScope(
          child: FlameTestApp(
            child: RiverpodAwareGameWidget(
              game: game,
              key: key,
            ),
          ),
        ),
      );
      await widgetTester.pump(Duration.zero);

      // Expect the game is ready to play
      expect(game.isAttached, true);
      expect(game.isMounted, true);
      expect(game.isLoaded, true);

      // Pump to ensure the custom component's lifecycle events are handled
      await widgetTester.pump(Duration.zero);

      // Expect that the GameWidget is initially listening to
      // numberProvider
      expect(key.currentState?.exists(numberProvider), true);

      // Replace the widget tree so that the GameWidget gets disposed
      await widgetTester.pumpWidget(Container());
      await widgetTester.pumpAndSettle();

      // Expect that the component has been removed from the game.
      expect(game.isAttached, false);

      // Expect that the key no longer has access to a state.
      expect(key.currentState, null);
    },
  );

  testWidgets('Rebuilds queued in the same frame run on the next frame', (
    widgetTester,
  ) async {
    final component = CountingComponent();
    final game = MyGame()..add(component);
    final key = GlobalKey<RiverpodAwareGameWidgetState>();
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await widgetTester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: FlameTestApp(
          child: RiverpodAwareGameWidget(game: game, key: key),
        ),
      ),
    );
    for (var i = 0; i < 3; i++) {
      await widgetTester.pump(Duration.zero);
    }
    final builds = component.builds;

    container.read(firstCounterProvider.notifier).increment();
    container.read(secondCounterProvider.notifier).increment();

    await widgetTester.pump(Duration.zero);
    expect(component.builds, builds + 1);
    await widgetTester.pump(Duration.zero);
    expect(component.builds, builds + 2);
    await widgetTester.pump(Duration.zero);
    expect(component.builds, builds + 2);
  });

  testWidgets('A queued rebuild is dropped when the widget is removed', (
    widgetTester,
  ) async {
    final game = MyGame()..add(CountingComponent());
    final key = GlobalKey<RiverpodAwareGameWidgetState>();
    final container = ProviderContainer();
    addTearDown(container.dispose);

    Widget buildApp({required bool showGame}) {
      return UncontrolledProviderScope(
        container: container,
        child: FlameTestApp(
          child: showGame
              ? RiverpodAwareGameWidget(game: game, key: key)
              : const SizedBox(),
        ),
      );
    }

    await widgetTester.pumpWidget(buildApp(showGame: true));
    for (var i = 0; i < 3; i++) {
      await widgetTester.pump(Duration.zero);
    }

    // The second change queues a rebuild, as one is already pending.
    container.read(firstCounterProvider.notifier).increment();
    container.read(secondCounterProvider.notifier).increment();

    // Remove the widget in the frame that would run the pending rebuild.
    await widgetTester.pumpWidget(buildApp(showGame: false));

    expect(widgetTester.takeException(), isNull);
  });

  testWidgets('The game can be garbage collected after removal', (
    widgetTester,
  ) async {
    final removedGame = await mountAndRemoveGame(widgetTester);
    // The last mounted game stays referenced, even with a plain GameWidget.
    await mountAndRemoveGame(widgetTester);

    await widgetTester.runAsync(collectGarbage);

    expect(removedGame.target, isNull);
  });
}
