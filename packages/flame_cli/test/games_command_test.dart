import 'dart:convert';

import 'package:flame_cli/flame_cli.dart';
import 'package:test/test.dart';
import 'package:vm_service/vm_service.dart' show VmService;

const _uri = 'http://127.0.0.1:1/abc=/';

const _games = {
  'games': [
    {
      'id': 1,
      'type': 'MyGame',
      'size': [800.0, 600.5],
      'attached': true,
      'current': false,
    },
    {
      'id': 2,
      'type': 'PlanetGame',
      'size': null,
      'attached': false,
      'current': true,
    },
  ],
};

/// A connection to an app with [_games], where only the ones that were created
/// with a version of Flame that [canSelect] games know about them.
class _FakeConnection({final bool canSelect = true})
    implements FlameConnection {
  final calls = <(String, Map<String, String>?)>[];
  bool isDisposed = false;

  @override
  bool supports(String method) => true;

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
    if (method == 'getGames') {
      if (!canSelect) {
        throw const FlameCliException(
          'The running game does not support getGames.',
          exitCode: ExitCode.unavailable,
        );
      }
      return _games;
    }
    return {'paused': true};
  }

  @override
  Future<void> dispose() async => isDisposed = true;
}

void main() {
  late StringBuffer out;
  late StringBuffer err;
  late _FakeConnection connection;

  setUp(() {
    out = StringBuffer();
    err = StringBuffer();
    connection = _FakeConnection();
  });

  Future<int> run(List<String> arguments) {
    return FlameCommandRunner(
      out: out,
      err: err,
      connect: (_) async => connection,
    ).run([...arguments, '--uri', _uri]);
  }

  test('games lists the games', () async {
    expect(await run(['games']), ExitCode.success.code);
    expect(
      out.toString(),
      'MyGame (id: 1) size 800,600.5, attached\n'
      'PlanetGame (id: 2) no size, not attached, current\n',
    );
  });

  test('games prints JSON', () async {
    expect(await run(['games', '--json']), ExitCode.success.code);
    expect(json.decode(out.toString()), _games);
  });

  test('--game is passed on with every call', () async {
    final exitCode = await run([
      'input',
      'tap',
      '1,2',
      '--game',
      'MyGame',
    ]);

    expect(exitCode, ExitCode.success.code);
    expect(connection.calls.map((call) => call.$1), ['getGames', 'tap']);
    expect(connection.calls.last.$2, {
      'x': '1.0',
      'y': '2.0',
      'game': 'MyGame',
    });
    expect(connection.isDisposed, isTrue);
  });

  test('no game is passed on without --game', () async {
    await run(['pause']);

    expect(connection.calls.single.$2, {'paused': 'true'});
  });

  test('--game fails when the game can not select one', () async {
    connection = _FakeConnection(canSelect: false);

    final exitCode = await run(['pause', '--game', 'MyGame']);

    expect(exitCode, ExitCode.unavailable.code);
    expect(connection.calls, hasLength(1));
    expect(connection.isDisposed, isTrue);
  });

  test('reload only takes --game together with --merge', () async {
    expect(await run(['reload', '--game', 'MyGame']), ExitCode.usage.code);
    expect(err.toString(), contains('--game needs --merge'));
  });

  test('wait names the game that was checked when it times out', () async {
    final exitCode = await run(['wait', 'resumed', '--timeout', '0']);

    expect(exitCode, ExitCode.tempFail.code);
    expect(
      err.toString(),
      contains('it is paused. The game that was checked is PlanetGame (id: 2)'),
    );
  });
}
