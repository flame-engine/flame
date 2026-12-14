import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ComponentList query caches', () {
    testWithFlameGame(
      'stay in sync with the children under removals',
      (game) async {
        final parent = Component();
        game.world.add(parent);
        await game.ready();
        parent.children.register<_A>();
        parent.children.register<_B>();

        final components = List.generate(
          40,
          (i) => i.isEven ? _A(priority: i % 3) : _B(priority: i % 4),
        );
        parent.addAll(components);
        await game.ready();
        _expectInSync(parent);

        // Removes from the front, the back and the middle of the caches in a
        // single frame, so that the backing list holds several tombstones.
        parent.removeAll([
          components[0],
          components[1],
          components[39],
          components[20],
          components[21],
        ]);
        await game.ready();
        _expectInSync(parent);

        parent.removeAll(parent.children.query<_A>().toList());
        await game.ready();
        _expectInSync(parent);
      },
    );

    testWithFlameGame(
      'stay in sync with the children under random churn',
      (game) async {
        final random = Random(42);
        final parent = Component();
        game.world.add(parent);
        await game.ready();
        parent.children.register<_A>();
        parent.children.register<_B>();

        final live = <Component>[];
        for (var step = 0; step < 200; step++) {
          final adds = random.nextInt(6);
          for (var i = 0; i < adds; i++) {
            final priority = random.nextInt(5);
            final component = switch (random.nextInt(3)) {
              0 => _A(priority: priority),
              1 => _B(priority: priority),
              _ => Component(priority: priority),
            };
            live.add(component);
            parent.add(component);
          }
          if (live.isNotEmpty && random.nextBool()) {
            live[random.nextInt(live.length)].priority = random.nextInt(5);
          }
          // Only components that have finished mounting can be removed
          // without racing their own add.
          final mounted = live.where((c) => c.isMounted).toList();
          final removals = mounted.isEmpty ? 0 : random.nextInt(5);
          for (var i = 0; i < removals && mounted.isNotEmpty; i++) {
            final component = mounted.removeAt(random.nextInt(mounted.length));
            live.remove(component);
            component.removeFromParent();
          }
          game.update(0);
          await game.ready();
          _expectInSync(parent);
        }
      },
    );
  });
}

void _expectInSync(Component parent) {
  final children = parent.children;
  // A manual scan, since whereType<T>() would answer from the cache too.
  expect(children.query<_A>(), [
    for (final c in children)
      if (c is _A) c,
  ]);
  expect(children.query<_B>(), [
    for (final c in children)
      if (c is _B) c,
  ]);
}

class _A({super.priority}) extends Component;

class _B({super.priority}) extends Component;
