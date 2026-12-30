import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_mcp/client.dart';
import 'package:dart_mcp/stdio.dart';
import 'package:flame_cli/flame_cli.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:vm_service/vm_service.dart' show VmService;

import 'fake_process.dart';

const _uri = 'http://127.0.0.1:1/abc=/';

/// A connection that answers the service extension calls with [responses],
/// and records the calls that were made.
class _FakeConnection(final Map<String, Map<String, dynamic>> responses)
    implements FlameConnection {
  final calls = <(String, Map<String, String>?)>[];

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
    return responses[method] ?? {};
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  late Directory directory;
  late _FakeConnection connection;
  late FakeProcess process;
  late List<String> flutterArguments;
  late ProcessStarter startProcess;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('flame_mcp_test').absolute;
    File(p.join(directory.path, 'pubspec.yaml')).createSync();
    connection = _FakeConnection({});
    process = FakeProcess();
    startProcess =
        (
          executable,
          arguments, {
          workingDirectory,
          runInShell = false,
          mode = ProcessStartMode.normal,
        }) async {
          flutterArguments = arguments;
          return process;
        };
  });

  tearDown(() => directory.deleteSync(recursive: true));

  /// Connects a client to a server through the `mcp` command.
  Future<ServerConnection> connect() async {
    final toServer = StreamController<List<int>>();
    // ignore: close_sinks, closed by closing out.
    final toClient = StreamController<List<int>>();
    final out = IOSink(toClient);
    addTearDown(toServer.close);
    final exitCode = FlameCommandRunner(
      out: out,
      err: StringBuffer(),
      workingDirectory: directory.parent,
      connect: (_) async => connection,
      startProcess:
          (
            executable,
            arguments, {
            workingDirectory,
            runInShell = false,
            mode = ProcessStartMode.normal,
          }) => startProcess(
            executable,
            arguments,
            workingDirectory: workingDirectory,
          ),
      input: toServer.stream,
    ).run(['mcp', '--directory', p.basename(directory.path)]);
    final server = MCPClient(Implementation(name: 'test', version: '1'))
        .connectServer(
          stdioChannel(input: toClient.stream, output: toServer),
        );
    addTearDown(() async {
      await server.shutdown();
      expect(await exitCode, 0);
      await out.close();
    });
    await server.initialize(
      InitializeRequest(
        protocolVersion: ProtocolVersion.latestSupported,
        capabilities: ClientCapabilities(),
        clientInfo: Implementation(name: 'test', version: '1'),
      ),
    );
    server.notifyInitialized();
    return server;
  }

  Future<CallToolResult> call(
    ServerConnection server,
    String name, [
    Map<String, Object?> arguments = const {},
  ]) {
    return server.callTool(CallToolRequest(name: name, arguments: arguments));
  }

  String textOf(CallToolResult result) {
    return result.content
        .where((content) => content.isText)
        .map((content) => (content as TextContent).text)
        .join('\n');
  }

  Object? jsonOf(CallToolResult result) => json.decode(textOf(result));

  group('tools', () {
    test('are listed by the server', () async {
      final server = await connect();
      final tools = (await server.listTools()).tools;
      expect(tools.map((tool) => tool.name), [
        'run',
        for (final tool in commandTools) tool.name,
      ]);
    });

    test('only have arguments that their command has', () {
      final runner = FlameCommandRunner(
        out: StringBuffer(),
        err: StringBuffer(),
      );
      for (final tool in commandTools) {
        final subcommand = tool.subcommand;
        final subcommands = subcommand == null
            ? [<String>[]]
            : (tool.properties[subcommand]! as StringSchema).enumValues!.map(
                (value) => [value],
              );
        for (final names in subcommands) {
          final path = [...tool.command, ...names];
          var command = runner.commands[path.first]!;
          for (final name in path.skip(1)) {
            command = command.subcommands[name]!;
          }
          final options = tool.properties.keys
              .where((name) => name != subcommand)
              .where((name) => !tool.positionals.contains(name))
              .map(CommandTool.optionName);
          expect(
            command.argParser.options.keys,
            containsAll(options),
            reason: tool.name,
          );
          expect(tool.properties.keys, containsAll(tool.positionals));
          expect(tool.properties.keys, containsAll(tool.required));
        }
      }
    });

    test('translate their arguments to the command line', () {
      List<String> commandLine(String name, Map<String, Object?> arguments) {
        return commandTools
            .singleWhere((tool) => tool.name == name)
            .toCommandLine(arguments);
      }

      expect(
        commandLine('wait_component', {
          'type': '-Enemy',
          'where': ['angle > 1', 'priority == 2'],
          'atLeast': 2.0,
          'gone': false,
          'timeout': 0.5,
        }),
        [
          'wait',
          'component',
          '--where=angle > 1',
          '--where=priority == 2',
          '--at-least=2',
          '--timeout=0.5',
          '--json',
          '--',
          '-Enemy',
        ],
      );
      expect(
        commandLine('set', {
          'id': 7,
          'property': ['Player/name=a=b, c\nd', 'health=5'],
          'propertyNull': ['tint'],
        }),
        [
          'set',
          '--property',
          'Player/name=a=b, c\nd',
          '--property=health=5',
          '--property-null=tint',
          '--json',
          '--',
          '7',
        ],
      );
      expect(
        commandLine('overlay', {'overlay': 'Menu', 'action': 'only'}),
        ['overlay', 'only', '--json', '--', 'Menu'],
      );
      expect(
        commandLine('input_drag', {'to': '-1,2', 'fromComponent': '7'}),
        ['input', 'drag', '--from-component=7', '--json', '--', '-1,2'],
      );
      expect(
        commandLine('widget_enter', {'text': '-5', 'label': 'Age'}),
        ['widget', 'enter', '--label=Age', '--json', '--', '-5'],
      );
    });
  });

  group('commands', () {
    test('return their result as JSON', () async {
      final server = await connect();
      final result = await call(server, 'input_tap', {
        'position': '-10,20',
        'uri': _uri,
      });
      expect(result.isError, isFalse);
      expect(jsonOf(result), {
        'input': 'tap',
        'position': {'x': -10.0, 'y': 20.0},
      });
      expect(connection.calls.single.$1, 'tap');
    });

    test('set changes the properties of the game', () async {
      connection.responses['getComponentInfo'] = {
        'id': 7,
        'name': 'Player',
        'toString': 'Player()',
        'childCount': 0,
        'debugMode': false,
        'attributes': <String, Object>{},
      };
      connection.responses['getComponentInspectors'] = {
        'sections': [
          {
            'title': 'Player',
            'properties': [
              {
                'name': 'motto',
                'type': 'string',
                'value': '',
                'editable': true,
              },
            ],
          },
        ],
      };
      final server = await connect();
      final result = await call(server, 'set', {
        'id': 7,
        'property': ['motto=a=b, c\nd'],
        'uri': _uri,
      });
      expect(result.isError, isFalse, reason: textOf(result));
      expect(jsonOf(result), containsPair('sections', hasLength(1)));
      final (_, arguments) = connection.calls.singleWhere(
        (call) => call.$1 == 'setComponentInspectorProperty',
      );
      expect(arguments, {
        'id': '7',
        'section': 'Player',
        'property': 'motto',
        'value': 'a=b, c\nd',
      });
    });

    test('tree returns text', () async {
      connection.responses['getComponentTree'] = {
        'component_tree': {'id': 1, 'name': 'MyGame', 'children': <Object>[]},
      };
      final server = await connect();
      final result = await call(server, 'tree', {'uri': _uri, 'depth': 1});
      expect(textOf(result), startsWith('MyGame (id: 1)'));
    });

    test('report failures as tool errors', () async {
      final server = await connect();
      final noGame = await call(server, 'pause');
      expect(noGame.isError, isTrue);
      expect(
        jsonOf(noGame),
        containsPair('error', containsPair('kind', 'unavailable')),
      );

      final noGameText = await call(server, 'tree');
      expect(noGameText.isError, isTrue);
      expect(textOf(noGameText), contains('No running game was found'));

      final unknownArgument = await call(server, 'pause', {'frames': 1});
      expect(unknownArgument.isError, isTrue);
    });

    test('status is not an error when no game is running', () async {
      final server = await connect();
      final result = await call(server, 'status');
      expect(result.isError, isFalse);
      expect(jsonOf(result), containsPair('running', false));

      final invalid = await call(server, 'status', {'uri': _uri, 'port': 1});
      expect(invalid.isError, isTrue);
    });
  });

  group('images', () {
    final png = img.encodePng(img.Image(width: 4, height: 3));

    setUp(() {
      connection.responses['getGameSnapshot'] = {
        'snapshot': base64Encode(png),
      };
    });

    test('snapshot returns the image inline without leaving a file', () async {
      final server = await connect();
      final result = await call(server, 'snapshot', {'uri': _uri});
      final image = result.content.first as ImageContent;
      expect(image.mimeType, 'image/png');
      expect(base64Decode(image.data), png);
      expect(jsonOf(result), {
        'width': 4,
        'height': 3,
        'pixelRatio': 1.0,
        'bytes': png.length,
      });
      expect(directory.listSync().map((file) => p.basename(file.path)), [
        'pubspec.yaml',
      ]);
    });

    test('snapshot and diff also write the image when asked to', () async {
      final server = await connect();
      final result = await call(server, 'snapshot', {
        'uri': _uri,
        'output': 'before.png',
      });
      final before = File(p.join(directory.path, 'before.png'));
      expect(result.content.first.isImage, isTrue);
      expect(jsonOf(result), containsPair('path', before.path));
      expect(before.readAsBytesSync(), png);

      final changed = img.Image(width: 4, height: 3)
        ..setPixelRgb(1, 1, 255, 0, 0);
      File(
        p.join(directory.path, 'after.png'),
      ).writeAsBytesSync(img.encodePng(changed));
      final different = await call(server, 'diff', {
        'before': 'before.png',
        'after': 'after.png',
      });
      expect(different.content.first.isImage, isTrue);
      expect(jsonOf(different), containsPair('differingPixels', 1));

      final identical = await call(server, 'diff', {
        'before': 'before.png',
        'after': 'before.png',
      });
      expect(identical.content.single.isText, isTrue);
      expect(jsonOf(identical), containsPair('identical', true));
    });
  });

  group('run', () {
    test('waits for the game and stops it with the session', () async {
      final server = await connect();
      final running = call(server, 'run', {
        'arguments': ['-d', 'macos'],
        'instance': 'phone',
      });
      final portFile = projectFile(directory, controlPortFileName);
      while (!portFile.existsSync()) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      File(flutterArguments.last.split('=').last).writeAsStringSync(_uri);

      final result = await running;
      expect(flutterArguments.take(3), ['run', '-d', 'macos']);
      expect(result.isError, isFalse);
      expect(jsonOf(result), containsPair('reachable', true));
      expect(jsonOf(result), containsPair('name', 'phone'));

      await server.shutdown();
      while (process.input.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(process.input, 'q\n');
      // The server has to be done with flushing the input.
      await Future<void>.delayed(const Duration(milliseconds: 10));
      process.exit(0);
    });

    test('returns while the game is still starting', () async {
      final server = await connect();
      final result = await call(server, 'run', {'timeout': 0});
      expect(result.isError, isFalse);
      expect(textOf(result), contains('still starting'));
      process.exit(0);
    });

    test('reports the output of a game that exits', () async {
      final server = await connect();
      final running = call(server, 'run');
      process
        ..printLine('No supported devices found.')
        ..exit(1);
      final result = await running;
      expect(result.isError, isTrue);
      expect(textOf(result), contains('exited with 1'));
      expect(textOf(result), contains('No supported devices found.'));
    });

    test('reports when Flutter cannot be started', () async {
      startProcess = (
        executable,
        arguments, {
        workingDirectory,
        runInShell = false,
        mode = ProcessStartMode.normal,
      }) => throw ProcessException(executable, arguments, 'not found');
      final server = await connect();
      final result = await call(server, 'run');
      expect(result.isError, isTrue);
      expect(textOf(result), contains('Make sure that Flutter is installed'));
    });
  });

  test('a game that does not quit is killed', () async {
    final launcher = GameLauncher(
      directory,
      startProcess: startProcess,
      stopTimeout: Duration.zero,
    );
    await launcher.launch([], timeout: Duration.zero);
    await launcher.dispose();
    expect(process.exited, isTrue);
  });

  test('a directory that does not exist is a usage error', () async {
    final err = StringBuffer();
    final exitCode = await FlameCommandRunner(
      out: StringBuffer(),
      err: err,
      workingDirectory: directory,
    ).run(['mcp', '--directory', 'missing']);
    expect(exitCode, ExitCode.usage.code);
    expect(err.toString(), contains('does not exist'));
  });
}
