import 'dart:async';
import 'dart:io';

import 'package:flame_cli/flame_cli.dart';
import 'package:test/test.dart';

import 'fake_process.dart';

const _checkInterval = Duration(milliseconds: 20);

void main() {
  late Directory directory;
  late FakeProcess process;
  late RunInstance instance;
  late RunController controller;
  late Future<int> running;

  Future<void> settle() => Future<void>.delayed(_checkInterval * 4);

  setUp(() async {
    directory = Directory.systemTemp.createTempSync('flame_cli_test').absolute;
    process = FakeProcess();
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    instance = RunInstance.create(directory, server);
    controller = RunController(
      process: process,
      instance: instance,
      server: server,
      out: StringBuffer(),
      err: StringBuffer(),
      responseTimeout: const Duration(seconds: 2),
      ownershipCheckInterval: _checkInterval,
      uriCheckInterval: _checkInterval,
    );
    running = controller.run();
    while (!projectFile(directory, controlPortFileName).existsSync()) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  });

  tearDown(() async {
    if (!process.exited) {
      process.exit(0);
    }
    await running;
    directory.deleteSync(recursive: true);
  });

  test(
    'writes the control port and removes it when the process exits',
    () async {
      final portFile = projectFile(directory, controlPortFileName);
      expect(int.tryParse(portFile.readAsStringSync()), isNotNull);

      process.exit(5);

      expect(await running, 5);
      expect(portFile.existsSync(), isFalse);
      expect(projectFile(directory, logFileName).existsSync(), isTrue);
    },
  );

  test('presses r for a reload and responds with the result', () async {
    final response = sendRunRequest(directory, RunRequest.reload);
    await _untilInput(process, 'r\n');
    process
      ..printLine('Performing hot reload...')
      ..printLine('Reloaded 1 of 2 libraries in 123ms.');

    expect((await response).toJson(), {
      'ok': true,
      'message': 'Reloaded 1 of 2 libraries in 123ms.',
      'output': [
        'Performing hot reload...',
        'Reloaded 1 of 2 libraries in 123ms.',
      ],
    });
  });

  test('finishes a reload without changes on the web', () async {
    final response = sendRunRequest(directory, RunRequest.reload);
    await _untilInput(process, 'r\n');
    process.printLine('Reloaded application in 71ms.');

    expect((await response).ok, isTrue);
  });

  test('presses R for a restart', () async {
    final response = sendRunRequest(directory, RunRequest.restart);
    await _untilInput(process, 'R\n');
    process.printLine('Restarted application in 456ms.');

    expect((await response).ok, isTrue);
  });

  test('reports a failed reload with the output', () async {
    final response = sendRunRequest(directory, RunRequest.reload);
    await _untilInput(process, 'r\n');
    process
      ..printLine('lib/main.dart:3:1: Error: Expected ;')
      ..printLine('Try again after fixing the above error(s).');

    final result = await response;
    expect(result.ok, isFalse);
    expect(result.message, 'Try again after fixing the above error(s).');
    expect(result.output, contains('lib/main.dart:3:1: Error: Expected ;'));
  });

  test('reports a timeout when flutter run does not answer', () async {
    final result = await sendRunRequest(directory, RunRequest.reload);

    expect(result.ok, isFalse);
    expect(result.message, contains('did not report the result'));
  });

  test('reports when the process stops during a request', () async {
    final response = sendRunRequest(directory, RunRequest.reload);
    await _untilInput(process, 'r\n');
    process.exit(0);

    final result = await response;
    expect(result.ok, isFalse);
    expect(result.message, contains('stopped before'));
  });

  test(
    'presses q for a stop and responds once the files are removed',
    () async {
      final portFile = projectFile(directory, controlPortFileName);
      final uriFile = projectFile(directory, vmServiceUriFileName)
        ..writeAsStringSync('ws://127.0.0.1:1/abc=/ws');
      final response = sendRunRequest(directory, RunRequest.stop);
      await _untilInput(process, 'q\n');
      process.exit(0);

      final RunResponse(:ok, :message) = await response;
      expect(ok, isTrue);
      expect(message, 'Stopped the game.');
      expect(portFile.existsSync(), isFalse);
      expect(uriFile.existsSync(), isFalse);
      expect(await running, 0);
    },
  );

  test('reports when flutter run does not stop', () async {
    final result = await sendRunRequest(directory, RunRequest.stop);

    expect(result.ok, isFalse);
    expect(result.message, contains('did not stop within'));
    expect(process.input, 'q\n');
  });

  test('answers a status request without pressing a key', () async {
    final port = int.parse(
      projectFile(directory, controlPortFileName).readAsStringSync(),
    );
    final starting = await sendRunRequest(directory, RunRequest.status);
    final uriFile = instance.vmServiceUriFile..writeAsStringSync('');
    await settle();
    final empty = await sendRunRequest(directory, RunRequest.status);
    uriFile.writeAsStringSync('ws://127.0.0.1:1/abc=/ws\n');
    await settle();
    final started = await sendRunRequest(directory, RunRequest.status);

    expect(starting.toJson(), {
      'ok': true,
      'message': 'flutter run is running.',
      'output': <String>[],
      'status': {
        'projectDirectory': directory.path,
        'controlPort': port,
        'processId': 4242,
      },
    });
    expect(empty.status?.vmServiceUri, isNull);
    expect(started.status?.vmServiceUri, 'ws://127.0.0.1:1/abc=/ws');
    expect(
      projectFile(directory, vmServiceUriFileName).readAsStringSync(),
      'ws://127.0.0.1:1/abc=/ws',
    );
    expect(process.input, isEmpty);
  });

  test('answers a status request while another request waits', () async {
    final reload = sendRunRequest(directory, RunRequest.reload);
    await _untilInput(process, 'r\n');

    final status = await sendRunRequest(directory, RunRequest.status);
    expect(status.ok, isTrue);

    process.printLine('Reloaded 1 of 2 libraries in 123ms.');
    expect((await reload).ok, isTrue);
  });

  test('rejects unknown requests', () async {
    final port = int.parse(
      projectFile(directory, controlPortFileName).readAsStringSync(),
    );
    final socket = await Socket.connect(InternetAddress.loopbackIPv4, port);
    socket.writeln('dance');
    final line = await socket.map(String.fromCharCodes).join();
    socket.destroy();

    expect(line, contains('Unknown request: dance'));
  });

  group('when a newer flame run takes over the project', () {
    late File portFile;
    late File uriFile;
    late File logFile;

    setUp(() async {
      portFile = projectFile(directory, controlPortFileName);
      uriFile = projectFile(directory, vmServiceUriFileName);
      instance.vmServiceUriFile.writeAsStringSync('ws://127.0.0.1:1/old=/ws');
      logFile = projectFile(directory, logFileName);
      process.printLine('before');
      await settle();
      portFile.writeAsStringSync('1');
      uriFile.writeAsStringSync('ws://127.0.0.1:2/new=/ws');
      await settle();
    });

    test('stops writing to the log', () async {
      process.printLine('after');
      await settle();

      expect(logFile.readAsStringSync(), 'before\n');
    });

    test('leaves the files of the newer run alone when it exits', () async {
      process.exit(0);
      await running;

      expect(portFile.readAsStringSync(), '1');
      expect(uriFile.readAsStringSync(), 'ws://127.0.0.1:2/new=/ws');
    });

    test('takes the project back when the newer run stops', () async {
      portFile.deleteSync();
      uriFile.deleteSync();
      await settle();

      expect(portFile.readAsStringSync(), isNot('1'));
      expect(uriFile.readAsStringSync(), 'ws://127.0.0.1:1/old=/ws');
      final result = await sendRunRequest(directory, RunRequest.reload);
      expect(result.message, contains('did not report'));

      process.printLine('again');
      await settle();
      expect(logFile.readAsStringSync(), 'again\n');
    });
  });
}

Future<void> _untilInput(FakeProcess process, String input) async {
  while (process.input != input) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
