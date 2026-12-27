import 'dart:convert';
import 'dart:developer';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/devtools.dart';
import 'package:flame/game.dart';
import 'package:flame/src/devtools/connectors/component_inspector_connector.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

ComponentInspectorConnector get _connector {
  return DevToolsService.instance.connectors
      .whereType<ComponentInspectorConnector>()
      .single;
}

class _Player() extends PositionComponent {
  double speed = 120;
  int health = 3;
  bool isInvincible = false;
  String nickname = 'Ember';
  Vector2 target = Vector2(1, 2);
  int renderCount = 0;

  @override
  void render(Canvas canvas) {
    renderCount++;
  }
}

InspectorSection? _inspectPlayer(Component component) {
  if (component is! _Player) {
    return null;
  }
  return InspectorSection(
    title: 'Player',
    properties: [
      DoubleProperty(
        'speed',
        label: 'Speed',
        description: 'How fast the player runs.',
        get: () => component.speed,
        set: (value) => component.speed = value,
        step: 0.5,
        min: 0,
        max: 500,
      ),
      IntProperty(
        'health',
        get: () => component.health,
        set: (value) => component.health = value,
        min: 0,
      ),
      BoolProperty(
        'isInvincible',
        get: () => component.isInvincible,
        set: (value) => component.isInvincible = value,
      ),
      StringProperty(
        'nickname',
        get: () => component.nickname,
        set: (value) => component.nickname = value,
      ),
      Vector2Property(
        'target',
        get: () => component.target,
        set: (value) => component.target = value,
      ),
      AnchorProperty(
        'anchor',
        get: () => component.anchor,
        set: (value) => component.anchor = value,
      ),
      IntProperty('id', get: () => 7),
      IntProperty(
        'broken',
        get: () => 0,
        set: (value) => throw StateError('Can not be set'),
      ),
    ],
  );
}

void _register(ComponentInspector inspector) {
  DevToolsService.instance.registerInspector(inspector);
  addTearDown(() => DevToolsService.instance.unregisterInspector(inspector));
}

Future<List<dynamic>> _sections(Component component) async {
  final response = await _connector.getSections({
    'id': '${component.hashCode}',
  });
  expect(response.errorCode, isNull);
  final result = json.decode(response.result!) as Map<String, dynamic>;
  expect(result['id'], component.hashCode);
  return result['sections'] as List<dynamic>;
}

Future<ServiceExtensionResponse> _set(
  Component component,
  String property,
  String value, {
  String section = 'Player',
}) {
  return _connector.setProperty({
    'id': '${component.hashCode}',
    'section': section,
    'property': property,
    'value': value,
  });
}

void main() {
  group('ComponentInspectorConnector', () {
    group('getSections', () {
      testWithFlameGame('describes every type of property', (game) async {
        _register(_inspectPlayer);
        final player = _Player();
        await game.world.ensureAdd(player);

        expect(await _sections(player), [
          {
            'title': 'Player',
            'properties': [
              {
                'name': 'speed',
                'type': 'double',
                'value': 120.0,
                'editable': true,
                'label': 'Speed',
                'description': 'How fast the player runs.',
                'step': 0.5,
                'min': 0.0,
                'max': 500.0,
              },
              {
                'name': 'health',
                'type': 'int',
                'value': 3,
                'editable': true,
                'min': 0,
              },
              {
                'name': 'isInvincible',
                'type': 'bool',
                'value': false,
                'editable': true,
              },
              {
                'name': 'nickname',
                'type': 'string',
                'value': 'Ember',
                'editable': true,
              },
              {
                'name': 'target',
                'type': 'vector2',
                'value': [1.0, 2.0],
                'editable': true,
              },
              {
                'name': 'anchor',
                'type': 'anchor',
                'value': 'topLeft',
                'editable': true,
              },
              {'name': 'id', 'type': 'int', 'value': 7, 'editable': false},
              {'name': 'broken', 'type': 'int', 'value': 0, 'editable': true},
            ],
          },
        ]);
      });

      testWithFlameGame('is empty when no inspector applies', (game) async {
        _register(_inspectPlayer);
        final component = Component();
        await game.world.ensureAdd(component);

        expect(await _sections(component), isEmpty);
      });

      testWithFlameGame('keeps the order of the inspectors, each once', (
        game,
      ) async {
        InspectorSection first(Component _) =>
            const InspectorSection(title: 'First', properties: []);
        InspectorSection second(Component _) =>
            const InspectorSection(title: 'Second', properties: []);
        _register(first);
        _register(second);
        _register(first);
        final component = Component();
        await game.world.ensureAdd(component);

        expect(await _sections(component), [
          {'title': 'First', 'properties': <Object>[]},
          {'title': 'Second', 'properties': <Object>[]},
        ]);
      });

      testWithFlameGame('reports what throws without affecting the others', (
        game,
      ) async {
        _register((_) => throw StateError('no inspector'));
        _register(
          (_) => InspectorSection(
            title: 'Getter',
            properties: [
              IntProperty('value', get: () => throw StateError('no value')),
              IntProperty('other', get: () => 1),
            ],
          ),
        );
        _register(_inspectPlayer);
        final player = _Player();
        await game.world.ensureAdd(player);

        final sections = await _sections(player);

        expect(sections, hasLength(3));
        expect(sections[0], {
          'title': 'Failed inspector',
          'error': 'Bad state: no inspector',
        });
        expect(sections[1], {
          'title': 'Getter',
          'properties': [
            {
              'name': 'value',
              'type': 'int',
              'error': 'Bad state: no value',
              'editable': false,
            },
            {'name': 'other', 'type': 'int', 'value': 1, 'editable': false},
          ],
        });
        expect((sections[2] as Map)['properties'], isNotEmpty);

        // The property can still be set too.
        final response = await _set(player, 'speed', '10');
        expect(response.errorCode, isNull);
        expect(player.speed, 10);
      });

      testWithFlameGame('reports titles and names that are not unique', (
        game,
      ) async {
        _register(
          (_) => InspectorSection(
            title: 'Names',
            properties: [
              IntProperty('value', get: () => 1),
              IntProperty('value', get: () => 2),
            ],
          ),
        );
        _register((_) => const InspectorSection(title: 'Same', properties: []));
        _register((_) => const InspectorSection(title: 'Same', properties: []));
        final component = Component();
        await game.world.ensureAdd(component);

        expect(await _sections(component), [
          {
            'title': 'Names',
            'error': 'More than one property is named value.',
          },
          {'title': 'Same', 'properties': <Object>[]},
          {'title': 'Same', 'error': 'Another section has the same title.'},
        ]);
      });

      testWithFlameGame('encodes numbers that JSON does not have', (
        game,
      ) async {
        _register(_inspectPlayer);
        final player = _Player()
          ..speed = double.nan
          ..target = Vector2(double.infinity, 0);
        await game.world.ensureAdd(player);

        final section = (await _sections(player)).single as Map;
        final properties = (section['properties'] as List).cast<Map>();

        expect(properties[0]['value'], 'NaN');
        expect(properties[4]['value'], ['Infinity', 0.0]);
      });

      testWithFlameGame('responds with an error for an unknown component', (
        game,
      ) async {
        final response = await _connector.getSections({'id': '-1'});

        expect(response.errorCode, ServiceExtensionResponse.invalidParams);
        expect(response.errorDetail, 'No component found with id: -1');
      });
    });

    group('setProperty', () {
      testWithFlameGame('sets every type of property', (game) async {
        _register(_inspectPlayer);
        final player = _Player();
        await game.world.ensureAdd(player);

        final response = await _set(player, 'speed', '99.5');
        await _set(player, 'health', '1');
        await _set(player, 'isInvincible', 'true');
        await _set(player, 'nickname', '');
        await _set(player, 'target', '3.5,-4');
        await _set(player, 'anchor', 'center');

        expect(json.decode(response.result!), {
          'id': player.hashCode,
          'section': 'Player',
          'property': 'speed',
          'value': '99.5',
        });
        expect(player.speed, 99.5);
        expect(player.health, 1);
        expect(player.isInvincible, isTrue);
        expect(player.nickname, isEmpty);
        expect(player.target, Vector2(3.5, -4));
        expect(player.anchor, Anchor.center);

        await _set(player, 'anchor', 'Anchor(0.2, 0.3)');

        expect(player.anchor, const Anchor(0.2, 0.3));
      });

      testWithFlameGame('keeps a coordinate that is left out', (game) async {
        _register(_inspectPlayer);
        final player = _Player();
        await game.world.ensureAdd(player);

        await _set(player, 'target', '10,');
        expect(player.target, Vector2(10, 2));

        await _set(player, 'target', ',20');
        expect(player.target, Vector2(10, 20));
      });

      testWithFlameGame('rejects invalid values', (game) async {
        _register(_inspectPlayer);
        final player = _Player();
        await game.world.ensureAdd(player);

        const cases = [
          ('speed', 'abc', 'a number from 0.0 to 500.0'),
          ('speed', 'NaN', 'a number from 0.0 to 500.0'),
          ('speed', '-1', 'a number from 0.0 to 500.0'),
          ('speed', '501', 'a number from 0.0 to 500.0'),
          ('health', '1.5', 'a whole number of at least 0'),
          ('health', '-1', 'a whole number of at least 0'),
          ('isInvincible', 'yes', 'true or false'),
          ('target', '1', 'two numbers like 1.5,2'),
          ('target', ',', 'two numbers like 1.5,2'),
          ('target', '1,a', 'two numbers like 1.5,2'),
          ('anchor', 'middle', 'an anchor like center or Anchor(0.2, 0.3)'),
          (
            'anchor',
            'Anchor(a, 1)',
            'an anchor like center or Anchor(0.2, 0.3)',
          ),
        ];
        for (final (property, value, expected) in cases) {
          final response = await _set(player, property, value);

          expect(response.errorCode, ServiceExtensionResponse.invalidParams);
          expect(
            response.errorDetail,
            'Invalid value for $property, expected $expected: $value',
          );
        }
        expect(player.speed, 120);
        expect(player.health, 3);
        expect(player.isInvincible, isFalse);
        expect(player.target, Vector2(1, 2));
        expect(player.anchor, Anchor.topLeft);
      });

      testWithFlameGame('responds with an error when it can not be set', (
        game,
      ) async {
        _register(_inspectPlayer);
        final player = _Player();
        await game.world.ensureAdd(player);

        final readOnly = await _set(player, 'id', '8');
        final throwing = await _set(player, 'broken', '1');
        final noProperty = await _set(player, 'mana', '1');
        final noSection = await _set(player, 'speed', '1', section: 'Enemy');
        final noComponent = await _connector.setProperty({'id': '-1'});
        final noValue = await _connector.setProperty({
          'id': '${player.hashCode}',
          'section': 'Player',
          'property': 'nickname',
        });

        expect(
          [
            for (final response in [
              readOnly,
              throwing,
              noProperty,
              noSection,
              noComponent,
              noValue,
            ])
              (response.errorCode, response.errorDetail),
          ],
          [
            for (final detail in [
              'The property id is read-only.',
              'Could not set broken: Bad state: Can not be set',
              'The section Player has no property: mana',
              'The component with id ${player.hashCode} has no section: Enemy',
              'No component found with id: -1',
              'Missing the value parameter.',
            ])
              (ServiceExtensionResponse.invalidParams, detail),
          ],
        );
      });

      testWidgets('repaints the game while it is paused', (tester) async {
        _register(_inspectPlayer);
        final game = FlameGame();
        final player = _Player();
        game.world.add(player);
        await tester.pumpWidget(GameWidget(game: game));
        await tester.pump();
        game.pauseEngine();
        await tester.pump();
        player.renderCount = 0;

        await _set(player, 'speed', '1');
        await tester.pump();

        expect(player.renderCount, 1);
      });
    });
  });
}
