import 'dart:convert';
import 'dart:developer';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/devtools.dart';
import 'package:flame/game.dart';
import 'package:flame/src/devtools/connectors/component_inspector_connector.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

enum _State() {
  idle,
  running,
  jumping,
}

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

/// Has a nullable property of every type, whose values are in [values].
InspectorSection _nullableSection(Map<String, Object?> values) {
  return InspectorSection(
    title: 'Player',
    properties: [
      DoubleProperty.nullable(
        'double',
        get: () => values['double'] as double?,
        set: (value) => values['double'] = value,
        min: 1,
      ),
      IntProperty.nullable(
        'int',
        get: () => values['int'] as int?,
        set: (value) => values['int'] = value,
      ),
      BoolProperty.nullable(
        'bool',
        get: () => values['bool'] as bool?,
        set: (value) => values['bool'] = value,
      ),
      StringProperty.nullable(
        'string',
        get: () => values['string'] as String?,
        set: (value) => values['string'] = value,
      ),
      Vector2Property.nullable(
        'vector2',
        get: () => values['vector2'] as Vector2?,
        set: (value) => values['vector2'] = value,
      ),
      AnchorProperty.nullable(
        'anchor',
        get: () => values['anchor'] as Anchor?,
        set: (value) => values['anchor'] = value,
      ),
      EnumProperty.nullable(
        'enum',
        values: _State.values,
        get: () => values['enum'] as _State?,
        set: (value) => values['enum'] = value,
      ),
      ColorProperty.nullable(
        'color',
        get: () => values['color'] as Color?,
        set: (value) => values['color'] = value,
      ),
    ],
  );
}

void _register(ComponentInspector inspector) {
  DevToolsService.instance.registerInspector(inspector);
  addTearDown(() => DevToolsService.instance.unregisterInspector(inspector));
}

/// The sections of the inspectors that were registered.
Future<List<dynamic>> _sections(Component component) async {
  return [
    for (final section in await _allSections(component))
      if ((section as Map)['builtIn'] != true) section,
  ];
}

Future<List<dynamic>> _allSections(Component component) async {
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

      testWithFlameGame('describes the coordinates of a vector', (game) async {
        _register(
          (_) => const InspectorSection(
            title: 'Range',
            properties: [
              Vector2Property(
                'range',
                get: Vector2.zero,
                step: 0.1,
                xLabel: 'From',
                yLabel: 'To',
                xDescription: 'The start.',
                yDescription: 'The end.',
              ),
            ],
          ),
        );
        final component = Component();
        await game.world.ensureAdd(component);

        expect(await _sections(component), [
          {
            'title': 'Range',
            'properties': [
              {
                'name': 'range',
                'type': 'vector2',
                'value': [0.0, 0.0],
                'editable': false,
                'step': 0.1,
                'xLabel': 'From',
                'yLabel': 'To',
                'xDescription': 'The start.',
                'yDescription': 'The end.',
              },
            ],
          },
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

      testWithFlameGame('waits for an asynchronous setter', (game) async {
        var value = 0;
        _register(
          (_) => InspectorSection(
            title: 'Async',
            properties: [
              IntProperty(
                'value',
                get: () => value,
                set: (newValue) async {
                  await Future<void>.delayed(Duration.zero);
                  if (newValue < 0) {
                    throw StateError('Too low');
                  }
                  value = newValue;
                },
              ),
            ],
          ),
        );
        final component = Component();
        await game.world.ensureAdd(component);

        await _set(component, 'value', '5', section: 'Async');
        expect(value, 5);

        final response = await _set(
          component,
          'value',
          '-1',
          section: 'Async',
        );
        expect(
          response.errorDetail,
          'Could not set value: Bad state: Too low',
        );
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

    group('EnumProperty', () {
      testWithFlameGame('is described with its choices', (game) async {
        _register(
          (_) => InspectorSection(
            title: 'Player',
            properties: [
              EnumProperty(
                'state',
                values: _State.values,
                get: () => _State.running,
              ),
            ],
          ),
        );

        expect(await _sections(game.world), [
          {
            'title': 'Player',
            'properties': [
              {
                'name': 'state',
                'type': 'enum',
                'value': 'running',
                'editable': false,
                'values': ['idle', 'running', 'jumping'],
              },
            ],
          },
        ]);
      });

      testWithFlameGame('can only be set to one of its choices', (game) async {
        var state = _State.idle;
        _register(
          (_) => InspectorSection(
            title: 'Player',
            properties: [
              EnumProperty(
                'state',
                values: const [_State.idle, _State.running],
                get: () => state,
                set: (value) => state = value,
              ),
            ],
          ),
        );

        final response = await _set(game.world, 'state', 'running');
        expect(response.errorCode, isNull);
        expect(state, _State.running);

        for (final value in ['jumping', 'flying', '']) {
          final response = await _set(game.world, 'state', value);
          expect(response.errorCode, ServiceExtensionResponse.invalidParams);
          expect(
            response.errorDetail,
            'Invalid value for state, expected one of idle, running: $value',
          );
        }
        expect(state, _State.running);
      });
    });

    group('ColorProperty', () {
      late Color color;

      InspectorSection inspect(Component _) {
        return InspectorSection(
          title: 'Player',
          properties: [
            ColorProperty(
              'color',
              get: () => color,
              set: (value) => color = value,
            ),
          ],
        );
      }

      testWithFlameGame('is encoded as #AARRGGBB in sRGB', (game) async {
        _register(inspect);

        for (final (value, code) in const [
          (Color(0x80FF0a00), '#80FF0A00'),
          (Color(0x00000001), '#00000001'),
          (
            Color.from(
              alpha: 1,
              red: 1,
              green: 1,
              blue: 1,
              colorSpace: ColorSpace.displayP3,
            ),
            '#FFFFFFFF',
          ),
          (
            Color.from(
              alpha: 1,
              red: 0,
              green: 1,
              blue: 0,
              colorSpace: ColorSpace.displayP3,
            ),
            '#FF00FF00',
          ),
        ]) {
          color = value;
          final section = (await _sections(game.world)).single as Map;
          expect(section['properties'], [
            {
              'name': 'color',
              'type': 'color',
              'value': code,
              'editable': true,
            },
          ]);
        }
      });

      testWithFlameGame('is set with #AARRGGBB', (game) async {
        _register(inspect);
        color = const Color(0xFF000000);

        final response = await _set(game.world, 'color', '#80ff0A00');
        expect(response.errorCode, isNull);
        expect(color, const Color(0x80FF0A00));

        for (final value in ['80FF0A00', '#FF0A00', '#80FF0A0G', 'red']) {
          final response = await _set(game.world, 'color', value);
          expect(response.errorCode, ServiceExtensionResponse.invalidParams);
          expect(
            response.errorDetail,
            'Invalid value for color, expected a color like #AARRGGBB: $value',
          );
        }
        expect(color, const Color(0x80FF0A00));
      });
    });

    group('nullable properties', () {
      Future<ServiceExtensionResponse> setNull(
        Component component,
        String property,
      ) {
        return _connector.setProperty({
          'id': '${component.hashCode}',
          'section': 'Player',
          'property': property,
          'is_null': 'true',
        });
      }

      testWithFlameGame('can be null and set to and from null', (game) async {
        final values = <String, Object?>{};
        _register((_) => _nullableSection(values));

        Future<List<Map>> properties() async {
          final section = (await _sections(game.world)).single as Map;
          return (section['properties'] as List).cast<Map>();
        }

        for (final property in await properties()) {
          expect(property, containsPair('value', null));
          expect(property, containsPair('nullable', true));
          expect(property, isNot(contains('error')));
          expect(property['type'], property['name']);
        }

        for (final (name, text, value, encoded) in [
          ('double', '1.5', 1.5, 1.5),
          ('int', '2', 2, 2),
          ('bool', 'false', false, false),
          ('string', '', '', ''),
          ('string', 'null', 'null', 'null'),
          ('vector2', '1,2', Vector2(1, 2), [1.0, 2.0]),
          ('anchor', 'center', Anchor.center, 'center'),
          ('enum', 'idle', _State.idle, 'idle'),
          ('color', '#80FF0000', const Color(0x80FF0000), '#80FF0000'),
        ]) {
          final response = await _set(game.world, name, text);
          expect(response.errorCode, isNull);
          expect(values[name], value);
          final property = (await properties()).singleWhere(
            (property) => property['name'] == name,
          );
          expect(property['value'], encoded);

          final nullResponse = await setNull(game.world, name);
          expect(nullResponse.errorCode, isNull);
          expect(
            json.decode(nullResponse.result!),
            containsPair('value', null),
          );
          expect(values[name], isNull);
        }
      });

      testWithFlameGame('infer the type of an enum', (game) async {
        _State? state;
        _register(
          (_) => InspectorSection(
            title: 'Player',
            properties: [
              EnumProperty.nullable(
                'state',
                values: _State.values,
                get: () => state,
                set: (value) => state = value,
              ),
            ],
          ),
        );

        await _set(game.world, 'state', 'jumping');

        expect(state, _State.jumping);
      });

      testWithFlameGame('keep the constraints of their type', (game) async {
        final values = <String, Object?>{};
        _register((_) => _nullableSection(values));

        final section = (await _sections(game.world)).single as Map;
        final properties = section['properties'] as List;
        expect(properties.first, containsPair('min', 1.0));
        expect(properties[6], containsPair('values', hasLength(3)));

        final response = await _set(game.world, 'double', '0');
        expect(
          response.errorDetail,
          'Invalid value for double, expected a number of at least 1.0: 0',
        );
        expect(values, isEmpty);
      });

      testWithFlameGame('describe the coordinates of a vector', (game) async {
        _register(
          (_) => InspectorSection(
            title: 'Player',
            properties: [
              Vector2Property.nullable(
                'range',
                get: () => null,
                step: 0.1,
                xLabel: 'From',
                yLabel: 'To',
                xDescription: 'The start.',
                yDescription: 'The end.',
              ),
            ],
          ),
        );

        final section = (await _sections(game.world)).single as Map;
        expect(section['properties'], [
          {
            'name': 'range',
            'type': 'vector2',
            'value': null,
            'editable': false,
            'nullable': true,
            'step': 0.1,
            'xLabel': 'From',
            'yLabel': 'To',
            'xDescription': 'The start.',
            'yDescription': 'The end.',
          },
        ]);
      });

      testWithFlameGame('wait for an asynchronous setter', (game) async {
        int? value = 1;
        bool? isActive = true;
        _register(
          (_) => InspectorSection(
            title: 'Player',
            properties: [
              IntProperty.nullable(
                'value',
                get: () => value,
                set: (newValue) async {
                  await Future<void>.delayed(Duration.zero);
                  value = newValue;
                },
              ),
              BoolProperty.nullable(
                'isActive',
                get: () => isActive,
                set: (newValue) async {
                  await Future<void>.delayed(Duration.zero);
                  isActive = newValue;
                },
              ),
            ],
          ),
        );

        await setNull(game.world, 'value');
        await setNull(game.world, 'isActive');

        expect(value, isNull);
        expect(isActive, isNull);
      });

      testWithFlameGame('need both coordinates of a vector that is null', (
        game,
      ) async {
        final values = <String, Object?>{};
        _register((_) => _nullableSection(values));

        final response = await _set(game.world, 'vector2', '1,');

        expect(
          response.errorDetail,
          'Could not set vector2: '
          'Bad state: It is null, so x and y are needed.',
        );
        expect(values, isEmpty);
      });

      testWithFlameGame('have no value when the getter throws', (game) async {
        _register(
          (_) => InspectorSection(
            title: 'Player',
            properties: [
              IntProperty.nullable('int', get: () => throw StateError('no')),
            ],
          ),
        );

        final section = (await _sections(game.world)).single as Map;
        expect(section['properties'], [
          {
            'name': 'int',
            'type': 'int',
            'error': 'Bad state: no',
            'editable': false,
            'nullable': true,
          },
        ]);
      });

      testWithFlameGame('are the only ones that can be set to null', (
        game,
      ) async {
        _register(_inspectPlayer);
        final player = _Player();
        await game.world.ensureAdd(player);

        final response = await setNull(player, 'nickname');

        expect(response.errorCode, ServiceExtensionResponse.invalidParams);
        expect(
          response.errorDetail,
          'Invalid value for nickname, expected a text: null',
        );
        expect(player.nickname, 'Ember');
      });
    });
  });
}
