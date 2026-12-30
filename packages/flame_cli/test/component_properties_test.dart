import 'package:flame_cli/flame_cli.dart';
import 'package:test/test.dart';
import 'package:vm_service/vm_service.dart' show VmService;

const _uri = 'http://127.0.0.1:1/abc=/';

/// A game with components that each have the given `sections`, by their id.
///
/// Changing a property changes its value in the section, like in a real game.
class _FakeConnection(
  final Map<int, List<Map<String, Object?>>> sections, {
  final bool isOldVersion = false,
}) implements FlameConnection {
  final calls = <(String, Map<String, String>?)>[];

  /// The components that are in the tree, but removed right after it was read.
  final removed = <int>{};

  /// Whether the app has no game anymore after the tree was read.
  bool isGameGone = false;

  Iterable<(String, Map<String, String>?)> callsTo(String method) =>
      calls.where((call) => call.$1 == method);

  @override
  bool supports(String method) =>
      !isOldVersion || method != 'getComponentInspectors';

  @override
  VmService get service => throw UnimplementedError();

  @override
  String get isolateId => throw UnimplementedError();

  @override
  String get uri => _uri;

  @override
  Future<Map<String, dynamic>> call(
    String method, {
    Map<String, String>? args,
  }) async {
    calls.add((method, args));
    final id = int.tryParse(args?['id'] ?? '');
    switch (method) {
      case 'getComponentTree':
        return {
          'component_tree': {
            ..._node(1, 'MyGame'),
            'children': [for (final id in sections.keys) _node(id, 'Player')],
          },
        };
      case 'getComponentInfo':
        return {..._node(id!, 'Player'), 'childCount': 0, 'debugMode': false};
      case 'getComponentInspectors':
        if (isGameGone) {
          throw const FlameCliException(
            'No FlameGame has been created yet.',
            exitCode: ExitCode.data,
          );
        }
        if (removed.contains(id)) {
          throw FlameCliException(
            'MyGame (id: 1): No component found with id: $id',
            exitCode: ExitCode.data,
          );
        }
        return {'sections': sections[id]};
      case 'setComponentInspectorProperty':
        final properties =
            sections[id]!.firstWhere(
                  (section) =>
                      section['title'] == args!['section'] &&
                      '${section['builtIn'] ?? false}' ==
                          (args['builtIn'] ?? 'false'),
                )['properties']!
                as List<Map<String, Object?>>;
        properties.singleWhere(
          (property) => property['name'] == args!['property'],
        )['value'] = args!['value'];
        return {};
    }
    return {};
  }

  static Map<String, Object?> _node(int id, String name) {
    return {
      'id': id,
      'name': name,
      'toString': '$name()',
      'attributes': {'priority': id},
      'children': <Object>[],
    };
  }

  @override
  Future<void> dispose() async {}
}

class _FakeClock() extends WaitClock {
  Duration elapsed = Duration.zero;

  /// Called every time that a command waits for the next check.
  void Function()? onSleep;

  @override
  Duration Function() start() =>
      () => elapsed;

  @override
  Future<void> sleep(Duration duration) async {
    elapsed += duration;
    onSleep?.call();
  }
}

Map<String, Object?> _property(
  String name,
  String type,
  Object? value, {
  bool editable = true,
  bool nullable = false,
  List<String>? values,
}) {
  return {
    'name': name,
    'type': type,
    'value': value,
    'editable': editable,
    if (nullable) 'nullable': true,
    'values': ?values,
  };
}

Map<String, Object?> _section(
  String title,
  List<Map<String, Object?>> properties, {
  bool builtIn = false,
}) {
  return {
    'title': title,
    'properties': properties,
    if (builtIn) 'builtIn': true,
  };
}

const _failedProperty = {
  'name': 'level',
  'type': 'int',
  'error': 'Bad state: Not loaded',
  'editable': false,
};

const _failedSection = {
  'title': 'Inventory',
  'error': 'Bad state: No element',
};

void main() {
  late StringBuffer out;
  late StringBuffer err;
  late _FakeClock clock;
  late _FakeConnection connection;

  setUp(() {
    out = StringBuffer();
    err = StringBuffer();
    clock = _FakeClock();
  });

  Future<int> run(List<String> arguments) {
    return FlameCommandRunner(
      out: out,
      err: err,
      connect: (_) async => connection,
      waitClock: clock,
    ).run([...arguments, '--uri', _uri]);
  }

  group('inspect', () {
    test('prints the registered properties', () async {
      connection = _FakeConnection({
        2: [
          _section('Position', [
            _property('position', 'vector2', [1.0, 2.0]),
          ], builtIn: true),
          _section('Rendering', [
            _property('opacity', 'double', 0.5),
          ], builtIn: true),
          _section('Player', [
            _property('health', 'int', 3, editable: false),
            _property('velocity', 'vector2', [1.5, 'NaN']),
            _property('nickname', 'string', 'null'),
            _property('tint', 'color', null, nullable: true),
            _failedProperty,
          ]),
          _section('Position', [_property('lane', 'int', 1)]),
          _failedSection,
        ],
      });

      expect(await run(['inspect', '2']), 0);
      expect(
        out.toString(),
        endsWith(
          'toString: Player()\n'
          'Rendering (built-in):\n'
          '  opacity: 0.5\n'
          'Player:\n'
          '  health: 3 (read-only)\n'
          '  velocity: 1.5, NaN\n'
          '  nickname: "null"\n'
          '  tint: null\n'
          '  level: error: Bad state: Not loaded (read-only)\n'
          'Position:\n'
          '  lane: 1\n'
          'Inventory: error: Bad state: No element\n',
        ),
      );
    });

    test('works with a version of Flame without the inspectors', () async {
      connection = _FakeConnection({2: []}, isOldVersion: true);
      expect(await run(['inspect', '2']), 0);
      expect(out.toString(), endsWith('toString: Player()\n'));
      out.clear();
      expect(await run(['inspect', '2', '--json']), 0);
      expect(out.toString(), isNot(contains('sections')));
    });
  });

  group('set', () {
    Future<Map<String, String>?> set(List<String> arguments) async {
      expect(await run(['set', '2', ...arguments]), 0, reason: '$err');
      return connection.callsTo('setComponentInspectorProperty').last.$2;
    }

    Future<String> fail(List<String> arguments) async {
      expect(await run(['set', '2', ...arguments]), ExitCode.data.code);
      expect(connection.callsTo('setComponentInspectorProperty'), isEmpty);
      expect(connection.callsTo('setPositionComponentAttributes'), isEmpty);
      return err.toString();
    }

    test('changes properties by name or with their section', () async {
      connection = _FakeConnection({
        2: [
          _section('Player', [
            _property('health', 'int', 3),
            _property('motto', 'string', ''),
          ]),
        ],
      });

      expect(await set(['--property', 'health=5']), {
        'id': '2',
        'section': 'Player',
        'property': 'health',
        'value': '5',
      });
      expect(out.toString(), contains('  health: 5\n'));
      expect(
        await set(['-p', 'Player/motto=a=b, c']),
        containsPair('value', 'a=b, c'),
      );
      expect(await set(['-p', 'motto=']), containsPair('value', ''));
      expect(await set(['-p', 'motto=null']), containsPair('value', 'null'));
    });

    test('finds names and titles with the separators in them', () async {
      connection = _FakeConnection({
        2: [
          _section('A/B = C', [_property('x = y/z', 'int', 0)]),
        ],
      });
      final expected = allOf(
        containsPair('section', 'A/B = C'),
        containsPair('property', 'x = y/z'),
        containsPair('value', '1'),
      );
      expect(await set(['-p', 'x = y/z=1']), expected);
      expect(await set(['-p', 'A/B = C/x = y/z=1']), expected);
    });

    test('sets a nullable property to null', () async {
      connection = _FakeConnection({
        2: [
          _section('Player', [
            _property('tint', 'color', '#FF000000', nullable: true),
            _property('health', 'int', 3),
          ]),
        ],
      });
      expect(await fail(['-p', 'tint=null']), contains('--property-null'));
      expect(
        await fail(['--property-null', 'health']),
        contains('health cannot be null'),
      );
      expect(await set(['--property-null', 'tint']), {
        'id': '2',
        'section': 'Player',
        'property': 'tint',
        'is_null': 'true',
      });
      expect(out.toString(), contains('  tint: null\n'));
    });

    test('needs the section when several have the property', () async {
      connection = _FakeConnection({
        2: [
          _section('Anchor', [
            _property('anchor', 'anchor', 'center'),
          ], builtIn: true),
          _section('Anchor', [_property('anchor', 'anchor', 'topLeft')]),
          _section('Weapon', [_property('anchor', 'anchor', 'topLeft')]),
        ],
      });
      expect(
        await fail(['-p', 'anchor=center']),
        'The property anchor is ambiguous, use one of these instead: '
        'built-in/Anchor/anchor, registered/Anchor/anchor, Weapon/anchor\n',
      );
      err.clear();
      expect(
        await fail(['-p', 'Anchor/anchor=center']),
        contains(
          'Anchor/anchor is ambiguous, use one of these instead: '
          'built-in/Anchor/anchor, registered/Anchor/anchor\n',
        ),
      );
      expect(
        await set(['-p', 'built-in/Anchor/anchor=center']),
        allOf(
          containsPair('section', 'Anchor'),
          containsPair('builtIn', 'true'),
        ),
      );
      expect(
        await set(['-p', 'registered/Anchor/anchor=center']),
        allOf(containsPair('section', 'Anchor'), isNot(contains('builtIn'))),
      );
      expect(
        await set(['-p', 'Weapon/anchor=center']),
        containsPair('section', 'Weapon'),
      );
    });

    test('changes nothing when a property is unknown or read-only', () async {
      connection = _FakeConnection({
        2: [
          _section('Player', [
            _property('health', 'int', 3),
            _property('score', 'int', 3, editable: false),
          ]),
          _failedSection,
        ],
      });
      expect(
        await fail(['--angle', '1', '-p', 'health=5', '-p', 'speed=5']),
        'The component has no property speed. '
        'It has Player/health, Player/score. '
        'The section Inventory could not be read: Bad state: No element\n',
      );
      expect(
        await fail(['-p', 'health=5', '-p', 'score=5']),
        contains('The property score is read-only.'),
      );
    });
  });

  group('wait', () {
    Future<int> wait(List<String> arguments, {String timeout = '0'}) {
      out.clear();
      err.clear();
      connection.calls.clear();
      clock.elapsed = Duration.zero;
      return run(['wait', 'component', ...arguments, '-t', timeout]);
    }

    Future<bool> holds(String condition) async {
      final exitCode = await wait(['Player', '--where', condition]);
      expect(
        exitCode,
        anyOf(0, ExitCode.tempFail.code),
        reason: '$condition: $err',
      );
      return exitCode == 0;
    }

    test('compares every type of property', () async {
      connection = _FakeConnection({
        2: [
          _section('Player', [
            _property('health', 'int', 3),
            _property('speed', 'double', 1.5),
            _property('limit', 'double', 'Infinity'),
            // 0.1 as a float32.
            _property('velocity', 'vector2', [0.10000000149011612, -2.0]),
            _property('isAlive', 'bool', true),
            _property('nickname', 'string', 'The < "one"'),
            _property('empty', 'string', ''),
            _property('state', 'enum', 'idle', values: ['idle', 'running']),
            _property('handle', 'anchor', 'Anchor(0.2, 0.3)'),
            _property('tint', 'color', '#FF00AA00'),
            _property('target', 'vector2', null, nullable: true),
            _property('fuel', 'int', null, nullable: true),
          ]),
        ],
      });

      for (final condition in [
        'health <= 3',
        'health==3.0',
        'health != 4',
        'Player/health > 2',
        'registered/Player/health > 2',
        'speed < 2',
        'limit > 100',
        'velocity.x == 0.1',
        'Player/velocity.y < 0',
        'isAlive == true',
        'nickname == The < "one"',
        'nickname == "The < "one""',
        'nickname != "null"',
        'nickname != null',
        'empty == ""',
        'state == idle',
        'state != running',
        'handle == Anchor(0.2,0.3)',
        'tint == #ff00aa00',
        'target == null',
        'target.x == null',
        'fuel == null',
        'fuel != 3',
      ]) {
        expect(await holds(condition), isTrue, reason: condition);
      }
      for (final condition in [
        'health > 3',
        'health == null',
        'speed == 1',
        'velocity.y > 0',
        'isAlive == false',
        'nickname == null',
        'state == running',
        'fuel < 3',
        'fuel == 3',
        'fuel != null',
      ]) {
        expect(await holds(condition), isFalse, reason: condition);
      }
    });

    test('fails right away when a comparison makes no sense', () async {
      connection = _FakeConnection({
        2: [
          _section('Player', [
            _property('health', 'int', 3),
            _property('velocity', 'vector2', [0.0, 0.0]),
            _property('isAlive', 'bool', true),
            _property('state', 'enum', 'idle', values: ['idle', 'running']),
            _property('tint', 'color', '#FF00AA00'),
          ]),
          _section('Shield', [_property('health', 'int', 3)]),
        ],
      });
      for (final (condition, message) in [
        ('health > 1', 'use one of these instead: Player/health, Shield/'),
        ('Player/health == full', 'is a number'),
        ('velocity == 1', 'compare velocity.x or velocity.y'),
        ('isAlive > 1', 'only be compared with == and !='),
        ('isAlive == yes', 'is a boolean'),
        ('state == sleeping', 'is one of idle, running'),
        ('tint == red', 'is a color'),
      ]) {
        expect(
          await wait(['Player', '-w', condition], timeout: '10'),
          ExitCode.data.code,
          reason: condition,
        );
        expect(err.toString(), contains(message));
        expect(clock.elapsed, Duration.zero);
      }
    });

    test('polls until the property has changed', () async {
      final health = _property('health', 'int', 2);
      connection = _FakeConnection({
        2: [
          _section('Player', [health]),
        ],
      });
      clock.onSleep = () => health['value'] = (health['value']! as int) - 1;

      expect(
        await wait(['Player', '-w', 'health <= 0'], timeout: '10'),
        ExitCode.success.code,
      );
      expect(connection.callsTo('getComponentInspectors'), hasLength(3));
      expect(
        out.toString(),
        'Found 1 component with a type matching Player and health <= 0:\n'
        'Player (id: 2) priority 2\n',
      );
    });

    test('only reads the properties of the components that match', () async {
      connection = _FakeConnection({
        for (var id = 2; id < 6; id++)
          id: [
            _section('Player', [_property('health', 'int', id)]),
          ],
      });

      expect(
        await wait(['Player', '-w', 'health > 4', '-w', 'priority > 3']),
        0,
      );
      expect(
        connection.callsTo('getComponentInspectors').map((c) => c.$2!['id']),
        ['4', '5'],
      );
      expect(
        out.toString(),
        allOf(contains('id: 5'), isNot(contains('id: 4'))),
      );

      expect(await wait(['Player', '-w', 'priority > 3']), 0);
      expect(connection.callsTo('getComponentInspectors'), isEmpty);
    });

    test('ignores components that are removed meanwhile', () async {
      connection = _FakeConnection({
        2: [
          _section('Player', [_property('health', 'int', 3)]),
        ],
      })..removed.add(2);
      expect(await wait(['Player', '-w', 'health > 0', '--gone']), 0);
      expect(await holds('health > 0'), isFalse);
    });

    test('is not gone when there is no game', () async {
      connection = _FakeConnection({
        2: [
          _section('Player', [_property('health', 'int', 3)]),
        ],
      })..isGameGone = true;
      expect(
        await wait(['Player', '-w', 'health <= 0', '--gone']),
        ExitCode.tempFail.code,
      );
      expect(err.toString(), contains('no game has been created yet'));
    });

    test('is not gone when none of the components has the property', () async {
      connection = _FakeConnection({
        2: [
          _section('Player', [_property('health', 'int', 3)]),
        ],
        3: [],
      });
      expect(await wait(['Player', '-w', 'health <= 0', '--gone']), 0);
      expect(
        await wait(['Player', '-w', 'heath <= 0', '--gone']),
        ExitCode.tempFail.code,
      );
      expect(
        err.toString(),
        contains(
          'found 0, and none of the components has the property heath.',
        ),
      );
    });

    test('is not gone when a property could not be read', () async {
      connection = _FakeConnection({
        2: [
          _section('Player', [_property('level', 'int', 3)]),
        ],
        3: [
          _section('Player', [_failedProperty]),
        ],
        4: [_failedSection],
      });
      expect(await holds('level > 1'), isTrue);
      expect(
        await wait(['Player', '-w', 'level < 1', '--gone']),
        ExitCode.tempFail.code,
      );
      expect(
        err.toString(),
        contains(
          'found 0, and for Player (id: 3) the property level could not be '
          'read: Bad state: Not loaded.',
        ),
      );
      expect(
        await wait(['--id', '4', '-w', 'items > 1']),
        ExitCode.tempFail.code,
      );
      expect(
        err.toString(),
        contains('the section Inventory could not be read: Bad state: No'),
      );
    });
  });
}
