import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flame_cli/flame_cli.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:vm_service/vm_service.dart' show VmService;

import 'fake_process.dart';

const _checkInterval = Duration(milliseconds: 20);

class _FakeConnection(@override final String uri) implements FlameConnection {
  @override
  bool supports(String method) => true;

  @override
  VmService get service => throw UnimplementedError();

  @override
  String get isolateId => throw UnimplementedError();

  @override
  Future<Map<String, dynamic>> call(
    String method, {
    Map<String, String>? args,
  }) async => {'paused': uri.contains('paused')};

  @override
  Future<void> dispose() async {}
}

class _Run(
  final FakeProcess process,
  final RunInstance instance,
  final int port,
  final Future<int> done,
) {
  Future<void> stop() async {
    if (!process.exited) {
      process.exit(0);
    }
    await done;
  }
}

void main() {
  late Directory directory;
  late StringBuffer out;
  late StringBuffer err;
  late List<String> connectedUris;
  late List<_Run> runs;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('flame_cli_test').absolute;
    out = StringBuffer();
    err = StringBuffer();
    connectedUris = [];
    runs = [];
  });

  tearDown(() async {
    for (final run in runs) {
      await run.stop();
    }
    directory.deleteSync(recursive: true);
  });

  /// Starts an instance, which has the given Dart VM Service [uri] when it is
  /// not null.
  Future<_Run> start({String? name, String? device, String? uri}) async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final instance = RunInstance.create(directory, server);
    if (name != null) {
      await instance.claimName(name);
    }
    final process = FakeProcess();
    final controller = RunController(
      process: process,
      instance: instance,
      server: server,
      out: StringBuffer(),
      err: StringBuffer(),
      ownershipCheckInterval: _checkInterval,
      uriCheckInterval: _checkInterval,
    );
    final run = _Run(process, instance, server.port, controller.run());
    runs.add(run);
    if (device != null) {
      process.printLine('Launching lib/main.dart on $device in debug mode...');
    }
    if (uri != null) {
      instance.vmServiceUriFile.writeAsStringSync(uri);
    }
    await Future<void>.delayed(_checkInterval * 3);
    return run;
  }

  Future<int> run(List<String> arguments) {
    out.clear();
    return FlameCommandRunner(
      out: out,
      err: err,
      workingDirectory: directory,
      connect: (uri) async {
        connectedUris.add(uri);
        if (uri.contains('hangs')) {
          return await Completer<FlameConnection>().future;
        }
        return _FakeConnection(uri);
      },
    ).run(arguments);
  }

  Future<Map<String, dynamic>> runJson(List<String> arguments) async {
    await run([...arguments, '--json']);
    return json.decode(out.toString()) as Map<String, dynamic>;
  }

  group('RunInstance', () {
    test('is named after the device', () async {
      final run = await start(device: 'Pixel 9');

      expect(run.instance.device, 'Pixel 9');
      expect(run.instance.name, 'Pixel 9');
    });

    test('keeps its name when the device is known', () async {
      final run = await start(name: 'phone', device: 'Pixel 9');

      expect(run.instance.device, 'Pixel 9');
      expect(run.instance.name, 'phone');
    });

    test('gets a number when the name is taken', () async {
      await start(name: 'linux');
      final second = await start(device: 'Linux');
      final third = await start(name: 'linux');

      expect(second.instance.name, 'Linux-2');
      expect(third.instance.name, 'linux-3');
    });

    test('cannot have a chosen name that is taken', () async {
      await start(name: 'phone');

      expect(await run(['run', '--instance', 'Phone']), ExitCode.usage.code);
      expect(err.toString(), contains('Phone is already running'));
      expect(RunInstance.all(directory), hasLength(1));
    });

    test('replaces a stopped one with the same name', () async {
      final first = await start(name: 'phone');
      final other = await start(name: 'tablet');
      await first.stop();
      await other.stop();
      expect(first.instance.logFile.existsSync(), isTrue);
      expect(first.instance.controlPort, isNull);

      final second = await start(name: 'phone');

      expect(RunInstance.all(directory).map((instance) => instance.id), [
        other.instance.id,
        second.instance.id,
      ]);
    });

    test('replaces one that was killed', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final killed = RunInstance.create(directory, server);
      await killed.claimName('phone');
      await server.close();

      final run = await start(name: 'phone');

      expect(run.instance.name, 'phone');
      expect(RunInstance.all(directory).single.id, run.instance.id);
    });

    test('gets a unique name when several start at the same time', () async {
      final instances = [
        for (var i = 0; i < 4; i++) (await start()).instance,
      ];
      final claims = await Future.wait([
        for (final instance in instances)
          instance
              .claimName('phone', isExact: true)
              .then((_) => true, onError: (_) => false),
      ]);
      expect(claims, [true, false, false, false]);

      await Future.wait([
        for (final instance in instances.skip(1)) instance.claimName('phone'),
      ]);
      expect(instances.map((instance) => instance.name).toSet(), {
        'phone',
        'phone-2',
        'phone-3',
        'phone-4',
      });
    });

    test('takes the port of one that was killed', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final killed = RunInstance.create(directory, server);
      await killed.claimName('phone');

      // It has the same port, like after the first one was killed.
      final instance = RunInstance.create(directory, server);
      await instance.claimName('linux');
      await server.close();

      expect(killed.controlPort, isNull);
      expect(instance.controlPort, server.port);
    });

    test('leaves nothing behind when it never got a name', () async {
      final run = await start();
      await run.stop();

      expect(RunInstance.all(directory), isEmpty);
    });
  });

  group('the files of the project', () {
    late File portFile;
    late File uriFile;

    setUp(() {
      portFile = projectFile(directory, controlPortFileName);
      uriFile = projectFile(directory, vmServiceUriFileName);
    });

    test('only get the URI of the instance that owns them', () async {
      final first = await start(name: 'a');
      final second = await start(name: 'b');
      first.instance.vmServiceUriFile.writeAsStringSync('ws://a');
      await Future<void>.delayed(_checkInterval * 3);
      expect(uriFile.existsSync(), isFalse);

      second.instance.vmServiceUriFile.writeAsStringSync('ws://b');
      await Future<void>.delayed(_checkInterval * 3);
      expect(uriFile.readAsStringSync(), 'ws://b');
    });

    test('go back right away when the newer ones were killed', () async {
      final first = await start(name: 'a', uri: 'ws://a');
      final killed = <ServerSocket>[];
      for (var i = 0; i < 50; i++) {
        final server = await ServerSocket.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        RunInstance.create(directory, server);
        killed.add(server);
      }
      for (final server in killed) {
        await server.close();
      }

      portFile.deleteSync();
      await Future<void>.delayed(_checkInterval * 10);

      expect(portFile.readAsStringSync(), '${first.port}');
    });

    test('go back to the last instance that still runs', () async {
      await start(name: 'a', uri: 'ws://a');
      final second = await start(name: 'b', uri: 'ws://b');
      await start(name: 'c', uri: 'ws://c');
      final last = await start(name: 'd', uri: 'ws://d');
      expect(portFile.readAsStringSync(), '${last.port}');

      await runs[2].stop();
      await last.stop();
      await Future<void>.delayed(_checkInterval * 6);

      expect(portFile.readAsStringSync(), '${second.port}');
      expect(uriFile.readAsStringSync(), 'ws://b');
    });
  });

  group('status', () {
    test('lists all the instances', () async {
      final first = await start(
        name: 'phone',
        device: 'Pixel 9',
        uri: 'ws://paused',
      );
      final second = await start(name: 'linux', device: 'Linux', uri: 'ws://b');
      await start(name: 'web');

      // The one started last has no URI yet.
      expect(await run(['status']), ExitCode.unavailable.code);
      expect(out.toString(), startsWith('Running: yes\nName: web\n'));
      expect(
        out.toString(),
        endsWith(
          'Instances:\n'
          '  phone (Pixel 9) port ${first.port}, reachable, paused\n'
          '  linux (Linux) port ${second.port}, reachable\n'
          '  web port ${runs.last.port}, starting, current\n',
        ),
      );

      final result = await runJson(['status']);
      expect(result['name'], 'web');
      final instances = (result['instances'] as List).cast<Map>();
      expect(instances.map((i) => i['name']), ['phone', 'linux', 'web']);
      expect(instances.map((i) => i['device']), ['Pixel 9', 'Linux', null]);
      expect(instances.map((i) => i['current']), [false, false, true]);
      expect(instances.map((i) => i['reachable']), [true, true, false]);
    });

    test('does not wait for a game that hangs', () async {
      await start(name: 'phone', uri: 'ws://hangs');
      await start(name: 'linux', uri: 'ws://b');

      expect(await run(['status']), 0);
      expect(out.toString(), contains('phone port'));
      expect(out.toString(), contains('not reachable'));
    });

    test('shows a single instance by its name', () async {
      await start(name: 'phone', uri: 'ws://a');
      await start(name: 'linux', uri: 'ws://b');

      expect(await run(['status', '--instance', 'PHONE']), 0);
      expect(out.toString(), contains('Name: phone\n'));
      expect(out.toString(), isNot(contains('Instances')));

      final missing = await runJson(['status', '--instance', 'tablet']);
      expect(missing['running'], isFalse);
      expect(missing['error'], contains('No running instance is called'));
      expect(missing['error'], contains('phone (port'));
    });
  });

  group('--instance', () {
    test('selects the game of the commands', () async {
      await start(name: 'phone', device: 'Pixel 9', uri: 'ws://a');
      await start(name: 'linux', uri: 'ws://b');

      expect(await run(['pause']), 0);
      expect(await run(['pause', '--instance', 'phone']), 0);
      expect(await run(['pause', '--instance', 'pixel 9']), 0);

      expect(connectedUris, ['ws://b', 'ws://a', 'ws://a']);
    });

    test('works from a subdirectory', () async {
      await start(name: 'phone', uri: 'ws://a');
      final child = Directory(p.join(directory.path, 'lib'))..createSync();

      final status = await findRunningInstance(child, 'phone');

      expect(status.vmServiceUri, 'ws://a');
    });

    test('reports when there is not exactly one', () async {
      expect(
        await run(['pause', '--instance', 'phone']),
        ExitCode.unavailable.code,
      );
      expect(err.toString(), contains('No instance of the project'));

      err.clear();
      await start(name: 'a', device: 'Pixel 9');
      await start(name: 'b', device: 'Pixel 9');
      await run(['pause', '--instance', 'pixel 9']);
      expect(err.toString(), contains('Several running instances match'));

      err.clear();
      await run(['pause', '--instance', 'a']);
      expect(err.toString(), contains('still starting'));
    });

    test('selects the flame run of reload and stop', () async {
      final phone = await start(name: 'phone');
      final linux = await start(name: 'linux');

      final reloading = run(['reload', '--instance', 'phone']);
      while (phone.process.input != 'r\n') {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      phone.process.printLine('Reloaded 1 of 2 libraries in 1ms.');
      expect(await reloading, 0);

      final stopping = run(['stop', '--instance', 'phone']);
      while (phone.process.input != 'r\nq\n') {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      phone.process.exit(0);
      expect(await stopping, 0);
      expect(linux.process.input, isEmpty);

      expect(
        await run(['stop', '--instance', 'linux', '--port', '1']),
        ExitCode.usage.code,
      );
      expect(err.toString(), contains('cannot be combined with --port'));
    });

    test('follows a log until its instance is replaced', () async {
      final phone = await start(name: 'phone');
      final following = run(['logs', '--instance', 'phone', '--follow']);
      await Future<void>.delayed(_checkInterval);
      await phone.stop();
      await start(name: 'phone');

      expect(await following, 0);
    });

    test('selects the log, also after the game has stopped', () async {
      final phone = await start(name: 'phone');
      final linux = await start(name: 'linux');
      phone.process.printLine('from the phone');
      linux.process.printLine('from linux');
      await Future<void>.delayed(_checkInterval);
      await phone.stop();

      expect(await run(['logs', '--instance', 'phone']), 0);
      expect(out.toString(), 'from the phone\n');
      expect(await run(['logs']), 0);
      expect(out.toString(), 'from linux\n');

      expect(await run(['logs', '--instance', 'x']), 69);
      expect(err.toString(), contains('No log of an instance called x'));
    });
  });
}
