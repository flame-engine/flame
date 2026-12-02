import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ValueRoute', () {
    testWidgets('can return a value', (tester) async {
      final router = RouterComponent(
        initialRoute: '/',
        routes: {'/': Route(Component.new)},
      );
      await tester.pumpWidget(
        GameWidget(
          game: FlameGame(children: [router]),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(router.currentRoute.name, '/');

      final future = router.pushAndWait(
        _CustomValueRoute<int>(
          defaultValue: 100,
          builder: (route) {
            return _CustomComponent(
              onUpdate: (double dt) {
                Future.microtask(() => route.completeWith(5));
              },
            );
          },
        ),
      );
      await tester.pump();
      expect(await future, 5);
    });

    testWidgets('default return value', (tester) async {
      final router = RouterComponent(
        initialRoute: '/',
        routes: {'/': Route(Component.new)},
      );
      await tester.pumpWidget(
        GameWidget(
          game: FlameGame(children: [router]),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(router.currentRoute.name, '/');

      final future = router.pushAndWait(
        _CustomValueRoute<int>(
          defaultValue: 100,
          builder: (route) => Component(),
        ),
      );
      await tester.pump();
      router.pop();
      await tester.pump();
      expect(await future, 100);

      final future2 = router.pushAndWait(
        _CustomValueRoute<int>(
          defaultValue: 17,
          builder: (route) {
            return _CustomComponent(
              onUpdate: (double dt) {
                Future.microtask(() => route.complete());
              },
            );
          },
        ),
      );
      await tester.pump();
      expect(await future2, 17);
    });

    testWidgets('routes over the ValueRoute', (tester) async {
      final router = RouterComponent(
        initialRoute: '/',
        routes: {'/': Route(Component.new)},
      );
      await tester.pumpWidget(
        GameWidget(
          game: FlameGame(children: [router]),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(router.currentRoute.name, '/');

      final customRoute = _CustomValueRoute<String>(
        defaultValue: '',
        builder: (route) => Component(),
      );
      final future = router.pushAndWait(customRoute);
      router.pushRoute(Route(Component.new), name: 'one');
      router.pushRoute(Route(Component.new), name: 'two');
      await tester.pump();
      expect(router.currentRoute.name, 'two');

      customRoute.completeWith('ok!');
      await tester.pump();
      expect(await future, 'ok!');
      expect(router.currentRoute.name, '/');
    });

    testWidgets('calls onPush and onPop', (tester) async {
      final router = RouterComponent(
        initialRoute: '/',
        routes: {'/': Route(Component.new)},
      );
      await tester.pumpWidget(
        GameWidget(
          game: FlameGame(children: [router]),
        ),
      );
      await tester.pump();
      await tester.pump();

      final events = <String>[];
      final customRoute = _CustomValueRoute<int>(
        defaultValue: 0,
        builder: (route) => Component(),
        onPushed: (previousRoute) => events.add('push ${previousRoute?.name}'),
        onPopped: (nextRoute) => events.add('pop ${nextRoute.name}'),
      );
      final future = router.pushAndWait(customRoute);
      await tester.pump();
      expect(events, ['push /']);

      customRoute.completeWith(1);
      await tester.pump();
      expect(await future, 1);
      expect(events, ['push /', 'pop /']);
    });
  });
}

class _CustomValueRoute<T>({
  required T defaultValue,
  required final Component Function(_CustomValueRoute<T>) builder,
  final void Function(Route? previousRoute)? onPushed,
  final void Function(Route nextRoute)? onPopped,
}) extends ValueRoute<T> {
  this : super(value: defaultValue);

  @override
  Component build() => builder(this);

  @override
  void onPush(Route? previousRoute) => onPushed?.call(previousRoute);

  @override
  void onPop(Route nextRoute) => onPopped?.call(nextRoute);
}

class _CustomComponent({final void Function(double dt)? onUpdate})
    extends Component {
  @override
  void update(double dt) => onUpdate?.call(dt);
}
