import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flame_cli/flame_cli.dart';
import 'package:test/test.dart';
import 'package:vm_service/vm_service.dart';

/// Starts a Dart VM Service with one isolate for each of [ready], which tells
/// whether its app is ready, or is null if it can't evaluate expressions.
///
/// All of them have registered the service extensions already.
Future<HttpServer> _startService(List<bool?> ready) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    final socket = await WebSocketTransformer.upgrade(request);
    socket.listen((message) {
      final call = json.decode(message as String) as Map<String, dynamic>;
      final id = (call['params'] as Map?)?['isolateId'] as String?;
      final isReady = id == null ? null : ready[int.parse(id)];
      final result = switch (call['method']) {
        'getVM' => {
          'type': 'VM',
          'isolates': [
            for (var i = 0; i < ready.length; i++)
              {'type': '@Isolate', 'id': '$i'},
          ],
        },
        'getIsolate' => {
          'type': 'Isolate',
          'id': id,
          'extensionRPCs': ['ext.flame_devtools.getWidgets'],
          'libraries': [
            {
              'type': '@Library',
              'id': 'libraries/1',
              'uri': 'package:flame/src/devtools/dev_tools_service.dart',
            },
          ],
        },
        'evaluate' when isReady != null => {
          'type': '@Instance',
          'id': 'objects/1',
          'kind': 'Bool',
          'valueAsString': '$isReady',
        },
        _ => null,
      };
      socket.add(
        json.encode({
          'jsonrpc': '2.0',
          'id': call['id'],
          if (result == null)
            'error': {'code': 113, 'message': 'Not supported'}
          else
            'result': result,
        }),
      );
    }, onDone: socket.close);
  });
  return server;
}

void main() {
  group('connect', () {
    Future<String> connect(List<bool?> ready) async {
      final server = await _startService(ready);
      addTearDown(() => server.close(force: true));
      final connection = await FlameConnection.connect(
        'http://127.0.0.1:${server.port}/',
      );
      addTearDown(connection.dispose);
      return connection.isolateId;
    }

    test('skips an isolate that is not ready', () async {
      expect(await connect([false, true]), '1');
    });

    test('uses the extensions when it is unknown if it is ready', () async {
      expect(await connect([null]), '0');
    });

    test('fails when the app is not ready', () async {
      await expectLater(
        connect([false]),
        throwsA(
          isA<AppNotReadyException>().having(
            (e) => e.exitCode,
            'exitCode',
            ExitCode.unavailable,
          ),
        ),
      );
    });
  });

  group('call', () {
    late StreamController<String> responses;
    late List<String> requests;
    late FlameConnection connection;

    setUp(() {
      responses = StreamController<String>();
      requests = [];
      connection = FlameConnection.withService(
        'http://127.0.0.1:1/abc=/',
        VmService(responses.stream, requests.add),
        'isolates/1',
        {'ext.flame_devtools.getPaused'},
      );
    });

    tearDown(() => connection.dispose());

    test('fails as unavailable when the game stops during a call', () async {
      final call = connection.call('getPaused');
      await Future<void>.delayed(Duration.zero);
      expect(requests, hasLength(1));
      await responses.close();

      await expectLater(
        call,
        throwsA(
          isA<FlameCliException>()
              .having((e) => e.exitCode, 'exitCode', ExitCode.unavailable)
              .having((e) => e.message, 'message', contains('no longer')),
        ),
      );
    });

    test('fails as unavailable after the game has stopped', () async {
      await responses.close();
      await Future<void>.delayed(Duration.zero);

      await expectLater(
        connection.call('getPaused'),
        throwsA(
          isA<FlameCliException>().having(
            (e) => e.exitCode,
            'exitCode',
            ExitCode.unavailable,
          ),
        ),
      );
    });
  });

  group('webSocketUri', () {
    test('converts the uri printed by flutter run', () {
      expect(
        webSocketUri('http://127.0.0.1:50300/abc123=/').toString(),
        'ws://127.0.0.1:50300/abc123=/ws',
      );
    });

    test('uses a secure web socket for https', () {
      expect(
        webSocketUri('https://example.com/abc123=/').toString(),
        'wss://example.com/abc123=/ws',
      );
    });

    test('keeps a web socket uri as it is', () {
      expect(
        webSocketUri('ws://127.0.0.1:50300/abc123=/ws').toString(),
        'ws://127.0.0.1:50300/abc123=/ws',
      );
    });

    test('handles surrounding whitespace and no trailing slash', () {
      expect(
        webSocketUri(' http://127.0.0.1:50300/abc123= ').toString(),
        'ws://127.0.0.1:50300/abc123=/ws',
      );
    });
  });
}
