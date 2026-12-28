import 'dart:async';
import 'dart:io';

import 'package:flame_cli/flame_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'fake_process.dart';

ProcessStarter _starter(
  FutureOr<Process> Function(
    String executable,
    List<String> arguments,
    String? workingDirectory,
  )
  onStart,
) {
  return (
    executable,
    arguments, {
    workingDirectory,
    runInShell = false,
    mode = ProcessStartMode.normal,
  }) async => await onStart(executable, arguments, workingDirectory);
}

void main() {
  late Directory directory;
  late StringBuffer out;
  late StringBuffer err;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('flame_cli_test');
    out = StringBuffer();
    err = StringBuffer();
  });

  tearDown(() => directory.deleteSync(recursive: true));

  FlameCommandRunner createRunner(
    ProcessStarter startProcess, {
    Stream<List<int>>? input,
  }) {
    return FlameCommandRunner(
      out: out,
      err: err,
      workingDirectory: directory,
      startProcess: startProcess,
      input: input,
    );
  }

  test('runs flutter run and removes the uri files afterwards', () async {
    late String usedExecutable;
    late List<String> usedArguments;
    String? usedDirectory;

    final runner = createRunner(
      _starter((executable, arguments, workingDirectory) {
        usedExecutable = executable;
        usedArguments = arguments;
        usedDirectory = workingDirectory;
        final file = File(arguments.last.split('=').last);
        file.writeAsStringSync('http://127.0.0.1:1/abc=/');
        return FakeProcess(exitCode: 3);
      }),
    );

    final exitCode = await runner.run(['run', '-d', 'macos', '--release']);

    expect(exitCode, 3);
    expect(usedExecutable, 'flutter');
    final instance = RunInstance.all(directory.absolute).single;
    expect(usedArguments, [
      'run',
      '-d',
      'macos',
      '--release',
      '--vmservice-out-file=${instance.vmServiceUriFile.path}',
    ]);
    expect(usedDirectory, directory.path);
    expect(instance.vmServiceUriFile.existsSync(), isFalse);
    expect(vmServiceUriFile(directory.absolute).existsSync(), isFalse);
  });

  test('keeps the files in the root of the project', () async {
    File(p.join(directory.path, 'pubspec.yaml')).createSync();
    final lib = Directory(p.join(directory.path, 'lib'))..createSync();
    late List<String> usedArguments;
    final runner = FlameCommandRunner(
      out: out,
      err: err,
      workingDirectory: lib,
      startProcess: _starter((_, arguments, _) {
        usedArguments = arguments;
        return FakeProcess(exitCode: 0);
      }),
    );

    await runner.run(['run']);

    expect(
      usedArguments.last,
      startsWith(
        '--vmservice-out-file=${flameDirectory(directory.absolute).path}',
      ),
    );
    expect(projectFile(directory.absolute, logFileName).existsSync(), isTrue);
    expect(flameDirectory(lib).existsSync(), isFalse);
  });

  test('does not start when its files cannot be created', () async {
    flameDirectory(directory.absolute).parent.createSync(recursive: true);
    File(flameDirectory(directory.absolute).path).createSync();
    final runner = createRunner(
      _starter((_, _, _) => fail('flutter run should not be started')),
    );

    await expectLater(
      runner.run(['run']),
      throwsA(isA<FileSystemException>()),
    );
  });

  group('names the instance', () {
    Future<String?> nameFor(List<String> arguments) async {
      String? name;
      final runner = createRunner(
        _starter((_, usedArguments, _) {
          name = RunInstance.all(directory.absolute).last.name;
          expect(usedArguments.join(' '), isNot(contains('--instance')));
          return FakeProcess(exitCode: 0);
        }),
      );
      expect(await runner.run(['run', ...arguments]), 0);
      return name;
    }

    test('after the option or the device', () async {
      expect(await nameFor(['--instance', 'phone', '-d', 'x']), 'phone');
      expect(await nameFor(['-d', 'x', '--instance=my phone']), 'my phone');
      expect(await nameFor(['-d', 'linux']), 'linux');
      expect(await nameFor(['-dChrome']), 'Chrome');
      expect(await nameFor(['--device-id', 'chrome']), 'chrome');
      expect(await nameFor(['--device-id=chrome']), 'chrome');
      expect(await nameFor([]), isNull);
      expect(await nameFor(['--', '-d', 'x']), isNull);
    });

    test('and needs a name for the option', () async {
      for (final arguments in [
        ['--instance'],
        ['--instance='],
        ['--instance', '-d'],
      ]) {
        final runner = createRunner(
          _starter((_, _, _) => fail('flutter run should not be started')),
        );
        expect(
          await runner.run(['run', ...arguments]),
          ExitCode.usage.code,
        );
        expect(err.toString(), contains('--instance needs a name'));
      }
    });
  });

  test('mirrors the output to the terminal and the log', () async {
    final process = FakeProcess();
    final runner = createRunner(_starter((_, _, _) => process));

    final running = runner.run(['run']);
    process
      ..printLine('Launching lib/main.dart')
      ..printError('Something went wrong')
      ..exit(0);

    expect(await running, ExitCode.success.code);
    expect(out.toString(), contains('Launching lib/main.dart\n'));
    expect(
      out.toString(),
      contains(
        'flame run: reload, restart, stop and status reach this game',
      ),
    );
    expect(err.toString(), 'Something went wrong\n');
    expect(
      projectFile(directory.absolute, logFileName).readAsStringSync(),
      'Launching lib/main.dart\nSomething went wrong\n',
    );
  });

  test('forwards the input to flutter run', () async {
    final process = FakeProcess();
    final input = StreamController<List<int>>();
    final runner = createRunner(
      _starter((_, _, _) => process),
      input: input.stream,
    );

    final running = runner.run(['run']);
    input.add('r'.codeUnits);
    await Future<void>.delayed(Duration.zero);
    process.exit(0);
    await running;
    await input.close();

    expect(process.input, 'r');
  });

  test('is stopped by flame stop', () async {
    final process = FakeProcess();
    final running = createRunner(_starter((_, _, _) => process)).run(['run']);
    final portFile = projectFile(directory.absolute, controlPortFileName);
    while (!portFile.existsSync()) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    final stopOut = StringBuffer();
    final stopping = FlameCommandRunner(
      out: stopOut,
      err: err,
      workingDirectory: directory,
    ).run(['stop']);
    while (process.input != 'q\n') {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    process.exit(0);

    expect(await stopping, ExitCode.success.code);
    expect(stopOut.toString(), 'Stopped the game.\n');
    expect(portFile.existsSync(), isFalse);
    expect(await running, ExitCode.success.code);
  });

  test('prints an introduction before the help of flutter run', () async {
    late List<String> usedArguments;
    final runner = createRunner(
      _starter((_, arguments, _) {
        usedArguments = arguments;
        final process = FakeProcess()..printLine('Usage: flutter run');
        return process..exit(0);
      }),
    );

    expect(await runner.run(['run', '--help']), ExitCode.success.code);

    expect(usedArguments, ['run', '--help']);
    expect(out.toString(), startsWith('Run the game with `flutter run`'));
    expect(out.toString(), endsWith('Usage: flutter run\n'));
    expect(flameDirectory(directory.absolute).existsSync(), isFalse);
  });

  test('does not allow --vmservice-out-file', () async {
    final runner = createRunner(
      _starter((_, _, _) => fail('flutter run should not be started')),
    );

    final exitCode = await runner.run([
      'run',
      '--vmservice-out-file=uri.txt',
    ]);

    expect(exitCode, ExitCode.usage.code);
    expect(err.toString(), contains('sets --vmservice-out-file itself'));
  });

  test('reports when flutter cannot be started', () async {
    final runner = createRunner(
      _starter(
        (_, _, _) => throw const ProcessException('flutter', [], 'Not found'),
      ),
    );

    expect(await runner.run(['run']), ExitCode.unavailable.code);
    expect(err.toString(), contains('Make sure that Flutter is installed'));
    expect(RunInstance.all(directory.absolute), isEmpty);
  });
}
