import 'dart:async';

import 'package:flame/components.dart';
import 'package:flame/src/devtools/connectors/component_tree_connector.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

class _PendingLoadComponent() extends Component {
  @override
  Future<void> onLoad() => Completer<void>().future;
}

void main() {
  group('lifecycleState', () {
    test('reports Detached for a component that was never added', () {
      expect(lifecycleState(Component()), 'Detached');
    });

    testWithFlameGame('reports Loading while the component loads', (
      game,
    ) async {
      final component = _PendingLoadComponent();
      game.add(component);
      game.update(0);
      expect(lifecycleState(component), 'Loading');
    });

    testWithFlameGame('reports Mounted for a component in the game', (
      game,
    ) async {
      final component = Component();
      await game.ensureAdd(component);
      expect(lifecycleState(component), 'Mounted');
    });

    testWithFlameGame('reports Removing for a component being removed', (
      game,
    ) async {
      final component = Component();
      await game.ensureAdd(component);
      component.removeFromParent();
      expect(lifecycleState(component), 'Removing');
    });

    testWithFlameGame('reports Loaded for a component that was removed', (
      game,
    ) async {
      final component = Component();
      await game.ensureAdd(component);
      component.removeFromParent();
      await game.ready();
      expect(lifecycleState(component), 'Loaded');
    });
  });
}
