import 'package:flame/components.dart';
import 'package:flame/devtools.dart';
import 'package:flame/src/devtools/component_attributes.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

class _VisibilityComponent() extends Component with HasVisibility;

class _PaintComponent() extends Component with HasPaint;

void main() {
  group('componentAttributes', () {
    test('only reports the priority for a plain component', () {
      expect(componentAttributes(Component(priority: 3)), {'priority': 3});
    });

    test('reports the transform of a position component', () {
      final component = PositionComponent(
        position: Vector2(1, 2),
        size: Vector2(3, 4),
        angle: 0.5,
        scale: Vector2(2, 3),
        anchor: Anchor.center,
        priority: 7,
      );

      expect(componentAttributes(component), {
        'priority': 7,
        'position': [1.0, 2.0],
        'size': [3.0, 4.0],
        'angle': 0.5,
        'scale': [2.0, 3.0],
        'anchor': 'center',
      });
    });

    test('reports the text of a text component', () {
      final component = TextComponent(text: 'Hello', priority: 2);

      expect(componentAttributes(component), {
        'priority': 2,
        'position': [0.0, 0.0],
        'size': [component.width, component.height],
        'angle': 0.0,
        'scale': [1.0, 1.0],
        'anchor': 'topLeft',
        'text': 'Hello',
        'opacity': 1.0,
      });
    });

    test('reports an empty text', () {
      expect(componentAttributes(TextComponent())['text'], '');
    });

    test('reports the visibility of a component with HasVisibility', () {
      final component = _VisibilityComponent()..isVisible = false;

      expect(componentAttributes(component), {
        'priority': 0,
        'isVisible': false,
      });
    });

    test('reports the opacity of a component with HasPaint', () {
      final component = _PaintComponent()..opacity = 0.5;

      final attributes = componentAttributes(component);

      expect(attributes['opacity'], closeTo(0.5, 0.01));
      expect(attributes, isNot(contains('isVisible')));
    });

    test('reports neither for a component without the mixins', () {
      final attributes = componentAttributes(PositionComponent());

      expect(attributes, isNot(contains('isVisible')));
      expect(attributes, isNot(contains('opacity')));
    });
  });

  group('ComponentTreeNode', () {
    testWithFlameGame('includes the attributes of every component', (
      game,
    ) async {
      final player = PositionComponent(position: Vector2(5, 6));
      await game.world.ensureAdd(player);

      final node = ComponentTreeNode.fromComponent(game);
      final worldNode = node.children.singleWhere((c) => c.name == 'World');
      final playerNode = worldNode.children.single;

      expect(playerNode.id, player.hashCode);
      expect(playerNode.attributes['position'], [5.0, 6.0]);
      expect(playerNode.types, isEmpty);
      expect(playerNode.attributes, isNot(contains('text')));
      expect(worldNode.attributes, {'priority': game.world.priority});
    });

    testWithFlameGame('reports the types of a text component', (game) async {
      final label = TextComponent(text: 'Score');
      await game.world.ensureAdd(label);

      final node = ComponentTreeNode.fromComponent(game);
      final worldNode = node.children.singleWhere((c) => c.name == 'World');
      final labelNode = worldNode.children.single;

      expect(labelNode.types, {DevToolsComponentType.text});
      expect(labelNode.toJson()['types'], ['text']);
      expect(labelNode.attributes['text'], 'Score');
      expect(worldNode.types, isEmpty);
    });

    test('survives a round trip through JSON', () {
      final node = ComponentTreeNode(
        1,
        'Player',
        'Player()',
        [
          ComponentTreeNode(
            2,
            'Child',
            'Child()',
            [],
            isPositionComponent: false,
          ),
        ],
        isPositionComponent: true,
        attributes: {
          'priority': 1,
          'position': [1.0, 2.0],
          'text': '',
        },
        types: {DevToolsComponentType.text},
      );

      final decoded = ComponentTreeNode.fromJson(node.toJson());

      expect(decoded.toJson(), node.toJson());
      expect(decoded.types, {DevToolsComponentType.text});
    });

    test('reads JSON without attributes and types', () {
      final decoded = ComponentTreeNode.fromJson({
        'id': 1,
        'name': 'Player',
        'toString': 'Player()',
        'isPositionComponent': false,
        'children': <dynamic>[],
      });

      expect(decoded.attributes, isEmpty);
      expect(decoded.types, isEmpty);
    });

    test('skips types that it does not know', () {
      final decoded = ComponentTreeNode.fromJson({
        'id': 1,
        'name': 'Player',
        'toString': 'Player()',
        'isPositionComponent': false,
        'types': ['text', 'unknown'],
        'children': <dynamic>[],
      });

      expect(decoded.types, {DevToolsComponentType.text});
    });
  });
}
