import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:flame_cli/flame_cli.dart';
import 'package:test/test.dart';

/// The commands that take positional arguments. All the other ones have to
/// reject them, which includes the ones that are added later.
const _commandsWithArguments = {
  'create',
  'run',
  'inspect',
  'wait component',
  'wait overlay',
  'set',
  'time-scale',
  'seed',
  'debug',
  'overlay show',
  'overlay hide',
  'overlay only',
  'input tap',
  'input drag',
  'input pinch',
  'input scroll',
  'input key',
  'widget tap',
  'widget enter',
  'eval',
  'diff',
};

void main() {
  late Directory directory;
  late StringBuffer out;
  late StringBuffer err;

  FlameCommandRunner createRunner() {
    return FlameCommandRunner(
      out: out,
      err: err,
      workingDirectory: directory,
      startProcess: (
        _,
        _, {
        workingDirectory,
        runInShell = false,
        mode = .normal,
      }) => fail('No process should be started.'),
      connect: (_) => fail('No connection should be made.'),
      input: const Stream.empty(),
    );
  }

  setUp(() {
    directory = Directory.systemTemp.createTempSync('flame_cli_test');
    out = StringBuffer();
    err = StringBuffer();
  });

  tearDown(() => directory.deleteSync(recursive: true));

  final commands = _leafCommands(
    FlameCommandRunner(out: StringBuffer(), err: StringBuffer()).commands,
  ).toSet();

  test('the commands with arguments exist', () {
    expect(commands, containsAll(_commandsWithArguments));
  });

  for (final command in commands.difference(_commandsWithArguments)) {
    test('$command rejects unexpected arguments', () async {
      final exitCode = await createRunner().run([
        ...command.split(' '),
        'foo',
        'bar',
      ]);

      expect(exitCode, ExitCode.usage.code);
      expect(
        err.toString(),
        startsWith('Unexpected arguments for `flame $command`: foo bar\n'),
      );
      expect(out.toString(), isEmpty);
    });
  }

  for (final (arguments, suggestion) in [
    (['step', '3'], '--frames 3'),
    (['tree', 'foo'], '--filter foo'),
    (['tree', '2'], '--depth 2'),
    (['logs', '50'], '--lines 50'),
    (['snapshot', 'game.png'], '--output game.png'),
    (['snapshot', '12'], '--component 12'),
    (['overlays', 'foo'], 'flame overlay show foo'),
    (['mcp', 'my_game'], '--directory my_game'),
    (['status', 'http://127.0.0.1:1/'], '--uri http://127.0.0.1:1/'),
    (['tree', 'http://127.0.0.1:1/'], '--uri http://127.0.0.1:1/'),
  ]) {
    test('${arguments.join(' ')} suggests $suggestion', () async {
      expect(await createRunner().run(arguments), ExitCode.usage.code);
      expect(
        err.toString(),
        startsWith(
          'Unexpected argument for `flame ${arguments.first}`: '
          '${arguments.last}\nDid you mean `$suggestion`?\n',
        ),
      );
    });
  }

  test('suggests nothing when it is unclear what was meant', () async {
    expect(await createRunner().run(['pause', '1']), ExitCode.usage.code);
    expect(err.toString(), contains('Unexpected argument for `flame pause`'));
    expect(err.toString(), isNot(contains('Did you mean')));
  });

  test('reports unexpected arguments as JSON with --json', () async {
    expect(
      await createRunner().run(['step', '3', '--json']),
      ExitCode.usage.code,
    );
    expect(json.decode(out.toString()), {
      'error': {
        'message':
            'Unexpected argument for `flame step`: 3\n'
            'Did you mean `--frames 3`?',
        'exitCode': 64,
        'kind': 'usage',
      },
    });
    expect(err.toString(), isEmpty);
  });

  test('still prints the help with unexpected arguments', () async {
    for (final arguments in [
      ['step', '3', '--help'],
      ['--help', 'step', '3'],
    ]) {
      await expectLater(
        () async => expect(await createRunner().run(arguments), 0),
        prints(contains('Usage: flame step')),
      );
    }
    expect(err.toString(), isEmpty);
  });

  test('run passes positional arguments on to flutter run', () async {
    List<String>? usedArguments;
    final runner = FlameCommandRunner(
      out: out,
      err: err,
      workingDirectory: directory,
      startProcess:
          (
            _,
            arguments, {
            workingDirectory,
            runInShell = false,
            mode = .normal,
          }) {
            usedArguments = arguments;
            throw const ProcessException('flutter', []);
          },
      input: const Stream.empty(),
    );

    expect(
      await runner.run(['run', 'foo', '-d', 'linux', 'bar']),
      ExitCode.unavailable.code,
    );
    expect(usedArguments, containsAllInOrder(['foo', '-d', 'linux', 'bar']));
  });
}

/// The full names of the commands that have no subcommands.
Iterable<String> _leafCommands(
  Map<String, Command<int>> commands, [
  String prefix = '',
]) sync* {
  for (final MapEntry(key: name, value: command) in commands.entries) {
    if (command.subcommands.isEmpty) {
      yield '$prefix$name';
    } else {
      yield* _leafCommands(command.subcommands, '$prefix$name ');
    }
  }
}
