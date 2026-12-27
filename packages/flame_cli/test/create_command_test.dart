import 'dart:convert';
import 'dart:io';

import 'package:flame_cli/flame_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'fake_process.dart';

void main() {
  late Directory directory;
  late StringBuffer out;
  late StringBuffer err;
  late List<List<String>> calls;
  late List<String?> callDirectories;
  late List<List<String>> skillsCalls;
  late List<String?> skillsCallDirectories;
  late Process Function(List<String> arguments, String project) installSkills;
  late FlameCommandRunner runner;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('flame_cli_test').absolute;
    out = StringBuffer();
    err = StringBuffer();
    calls = [];
    callDirectories = [];
    skillsCalls = [];
    skillsCallDirectories = [];
    installSkills = (arguments, project) {
      for (final (i, argument) in arguments.indexed) {
        if (argument == '--agent') {
          final agent = CodingAgent.values.byName(arguments[i + 1]);
          for (final skill in ['flame-cli', 'flame-best-practices']) {
            File(
              p.join(project, agent.skillsDirectory, skill, 'SKILL.md'),
            ).createSync(recursive: true);
          }
        }
      }
      return FakeProcess()
        ..printLine('Installed')
        ..exit(0);
    };
    runner = FlameCommandRunner(
      out: out,
      err: err,
      workingDirectory: directory,
      startProcess:
          (
            executable,
            arguments, {
            workingDirectory,
            runInShell = false,
            mode = ProcessStartMode.normal,
          }) async {
            if (executable == 'dart') {
              skillsCalls.add(arguments);
              skillsCallDirectories.add(workingDirectory);
              return installSkills(arguments, workingDirectory!);
            }
            expect(executable, 'flutter');
            calls.add(arguments);
            callDirectories.add(workingDirectory);
            if (arguments.first == 'create') {
              final project = Directory(arguments.last)
                ..createSync(recursive: true);
              File(p.join(project.path, 'pubspec.yaml')).createSync();
            }
            return FakeProcess()
              ..printLine('flutter ${arguments[0]}')
              ..exit(0);
          },
    );
  });

  tearDown(() => directory.deleteSync(recursive: true));

  String read(String path) =>
      File(p.join(directory.path, 'my_game', path)).readAsStringSync();

  test('creates a game from the basics template by default', () async {
    expect(await runner.run(['create', 'my_game']), ExitCode.success.code);

    final project = p.join(directory.path, 'my_game');
    expect(calls, [
      [
        'create',
        '--empty',
        '--no-pub',
        '--project-name',
        'my_game',
        '--org',
        'com.example',
        '--description',
        'A new Flame game.',
        project,
      ],
      ['pub', 'remove', 'flutter_lints'],
      [
        'pub',
        'add',
        'flame@^2.0.0-dev.0',
        'dev:flame_lint',
        'dev:flame_test@^3.0.0-dev.0',
      ],
    ]);
    expect(callDirectories, [directory.path, project, project]);
    expect(read('lib/main.dart'), contains('class MyGame() extends FlameGame'));
    expect(
      read('test/player_test.dart'),
      contains("import 'package:my_game/main.dart';"),
    );
    expect(
      read('analysis_options.yaml'),
      'include: package:flame_lint/analysis_options.yaml\n',
    );
    expect(out.toString(), contains('Created the Flame game my_game'));
    expect(out.toString(), contains('flame run'));
  });

  test('passes the options on', () async {
    final exitCode = await runner.run([
      'create',
      'games/my_game',
      '--project-name',
      'space_shooter',
      '--org',
      'org.flame_engine',
      '--description',
      'Pew pew.',
      '--template',
      'simple',
      '--platforms',
      'macos',
      '--platforms',
      'web',
      '--packages',
      'flame_audio,flame_tiled',
      '--flame-version',
      '^1.30.0',
      '--overwrite',
    ]);

    expect(exitCode, ExitCode.success.code);
    expect(calls[0], [
      'create',
      '--empty',
      '--no-pub',
      '--project-name',
      'space_shooter',
      '--org',
      'org.flame_engine',
      '--description',
      'Pew pew.',
      '--platforms=macos,web',
      '--overwrite',
      p.join(directory.path, 'games', 'my_game'),
    ]);
    expect(calls[2], [
      'pub',
      'add',
      'flame@^1.30.0',
      'dev:flame_lint',
      'flame_audio',
      'flame_tiled',
    ]);
    expect(
      Directory(
        p.join(directory.path, 'games', 'my_game', 'test'),
      ).existsSync(),
      isFalse,
    );
  });

  test('writes every file of the example template', () async {
    await runner.run(['create', 'my_game', '-t', 'example']);

    for (final path in CreateTemplate.example.files.keys) {
      expect(
        File(p.join(directory.path, 'my_game', path)).existsSync(),
        isTrue,
        reason: path,
      );
    }
    expect(read('lib/player.dart'), contains('package:my_game/my_game.dart'));
    expect(read('lib/main.dart'), isNot(contains('{{')));
  });

  test('writes an AGENTS.md for the game', () async {
    await runner.run(['create', 'my_game']);

    expect(read('AGENTS.md'), startsWith('# my_game\n'));
    expect(read('AGENTS.md'), contains('flame snapshot'));
    expect(read('AGENTS.md'), isNot(contains('{{')));
  });

  test('keeps an existing AGENTS.md when overwriting', () async {
    File(p.join(directory.path, 'my_game', 'AGENTS.md'))
      ..createSync(recursive: true)
      ..writeAsStringSync('Mine');

    await runner.run(['create', 'my_game', '--overwrite']);

    expect(read('AGENTS.md'), 'Mine');
  });

  group('skills', () {
    test('are installed for the default agents', () async {
      final exitCode = await runner.run(['create', 'my_game', '--json']);

      expect(exitCode, ExitCode.success.code);
      expect(skillsCalls, [
        [
          'run',
          'skills@',
          'get',
          '--all',
          '--package',
          'flame',
          '--agent',
          'claude',
          '--agent',
          'generic',
        ],
      ]);
      expect(skillsCallDirectories, [p.join(directory.path, 'my_game')]);
      expect((jsonDecode(out.toString()) as Map)['skills'], [
        '.claude/skills/flame-best-practices',
        '.claude/skills/flame-cli',
        '.agents/skills/flame-best-practices',
        '.agents/skills/flame-cli',
      ]);
      expect(err.toString(), isNot(contains('could not be installed')));
    });

    test('are installed for the chosen agents', () async {
      await runner.run(['create', 'my_game', '--agents', 'cursor,copilot']);

      expect(skillsCalls.single.skip(6), [
        '--agent',
        'cursor',
        '--agent',
        'copilot',
      ]);
    });

    test('are not installed with --no-skills', () async {
      final exitCode = await runner.run([
        'create',
        'my_game',
        '--no-skills',
        '--json',
      ]);

      expect(exitCode, ExitCode.success.code);
      expect(skillsCalls, isEmpty);
      expect((jsonDecode(out.toString()) as Map)['skills'], isEmpty);
    });

    test('rejects unknown agents and agents with --no-skills', () async {
      expect(
        await runner.run(['create', 'my_game', '--agents', 'hal']),
        ExitCode.usage.code,
      );
      expect(
        await runner.run([
          'create',
          'my_game',
          '--no-skills',
          '--agents',
          'claude',
        ]),
        ExitCode.usage.code,
      );
      expect(calls, isEmpty);
    });

    final failures = <String, Process Function()>{
      'nothing is installed': () => FakeProcess(exitCode: 0),
      'the command fails': () => FakeProcess(exitCode: 1),
      'dart cannot be started': () =>
          throw const ProcessException('dart', [], 'Not found'),
    };
    for (final MapEntry(key: reason, value: start) in failures.entries) {
      test('only print a warning when $reason', () async {
        installSkills = (_, _) => start();

        expect(await runner.run(['create', 'my_game']), ExitCode.success.code);
        expect(out.toString(), contains('Created the Flame game my_game'));
        expect(err.toString(), contains('could not be installed'));
        expect(
          err.toString(),
          contains('dart run skills@ get --all --package flame'),
        );
      });
    }
  });

  test('refuses to overwrite an existing project', () async {
    File(
      p.join(directory.path, 'my_game', 'pubspec.yaml'),
    ).createSync(recursive: true);

    expect(await runner.run(['create', 'my_game']), ExitCode.data.code);
    expect(err.toString(), contains('already contains a project'));
    expect(calls, isEmpty);
  });

  test('validates the arguments', () async {
    expect(await runner.run(['create']), ExitCode.usage.code);
    expect(await runner.run(['create', 'My-Game']), ExitCode.usage.code);
    expect(err.toString(), contains('try "my_game" instead'));
    expect(
      await runner.run(['create', 'dir', '--project-name', 'flame']),
      ExitCode.usage.code,
    );
    expect(await runner.run(['create', 'dir', '--org', 'com-example']), 64);
    expect(await runner.run(['create', 'dir', '-t', 'fancy']), 64);
    expect(calls, isEmpty);
  });

  test('reports when flutter create fails', () async {
    final runner = FlameCommandRunner(
      out: out,
      err: err,
      workingDirectory: directory,
      startProcess: (
        _,
        _, {
        workingDirectory,
        runInShell = false,
        mode = ProcessStartMode.normal,
      }) async => FakeProcess(exitCode: 1),
    );

    expect(await runner.run(['create', 'my_game']), ExitCode.software.code);
    expect(err.toString(), contains('failed with exit code 1'));
  });

  group('validateProjectName', () {
    test('accepts valid package names', () {
      expect(validateProjectName('my_game'), isNull);
      expect(validateProjectName('_private'), isNull);
      expect(validateProjectName('game2'), isNull);
    });

    test('rejects invalid names with a suggestion', () {
      expect(validateProjectName('My_Game'), contains('try "my_game" instead'));
      expect(validateProjectName('my-game'), contains('try "my_game"'));
      expect(validateProjectName('2games'), isNot(contains('try')));
      expect(validateProjectName('class'), contains('not a valid'));
      expect(validateProjectName('native'), contains('not a valid'));
      expect(validateProjectName(''), contains('not a valid'));
    });

    test('rejects names that clash with dependencies', () {
      expect(validateProjectName('flame'), contains('clash'));
      expect(validateProjectName('flutter'), contains('clash'));
      expect(validateProjectName('test'), contains('clash'));
    });
  });
}
