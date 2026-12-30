import 'dart:async';
import 'dart:convert';

import 'package:flame_cli/flame_cli.dart';
import 'package:test/test.dart';
import 'package:vm_service/vm_service.dart' show VmService;

const _uri = 'http://127.0.0.1:1/abc=/';

const _imageCache = {
  'size_bytes': 3 * 1024 * 1024,
  'max_size_bytes': 8 * 1024 * 1024,
  'entries': [
    {'key': 'player.png', 'size_bytes': 2 * 1024 * 1024, 'retain_count': 2},
    {'key': 'enemy.png', 'size_bytes': 1024 * 1024, 'retain_count': 0},
  ],
};

/// Three frames that start 20 ms after each other.
const _frames = [
  {'startTime': 100000, 'elapsed': 9000, 'build': 2000, 'raster': 4000},
  {'startTime': 120000, 'elapsed': 6000, 'build': 1000, 'raster': 3000},
  {'startTime': 140000, 'elapsed': 12000, 'build': 6000, 'raster': 5000},
];

/// A Dart VM Service of a game that draws [frames] when they are listened to.
class _FakeService(final List<Map<String, int>> frames) {
  final _responses = StreamController<String>();

  /// The methods that were called, with their arguments.
  final calls = <(String, Map<String, dynamic>)>[];

  /// How often the components can be counted before the game stops.
  int samples = 100;

  late final connection = FlameConnection.withService(
    _uri,
    VmService(_responses.stream, _answer),
    'isolates/1',
    {
      'ext.flame_devtools.getComponentCount',
      'ext.flame_devtools.getImageCache',
      'ext.flame_devtools.evictUnusedImages',
    },
  );

  void _answer(String message) {
    final request = json.decode(message) as Map<String, dynamic>;
    final method = request['method'] as String;
    calls.add((method, request['params'] as Map<String, dynamic>? ?? {}));
    if (method == 'ext.flame_devtools.getComponentCount' &&
        calls.where((call) => call.$1 == method).length > samples) {
      _responses.close();
      return;
    }
    _send({
      'id': request['id'],
      'result': switch (method) {
        'streamListen' => {'type': 'Success'},
        'ext.flame_devtools.getComponentCount' => {'component_count': 42},
        'ext.flame_devtools.getImageCache' => _imageCache,
        'ext.flame_devtools.evictUnusedImages' => {'freed_bytes': 1536},
        _ => throw UnimplementedError(method),
      },
    });
    if (method == 'streamListen') {
      _sendEvent('Flutter.FrameworkInitialization', {});
      for (final frame in frames) {
        _sendEvent('Flutter.Frame', frame);
      }
    }
  }

  void _sendEvent(String kind, Map<String, Object> data) {
    _send({
      'method': 'streamNotify',
      'params': {
        'streamId': 'Extension',
        'event': {
          'type': 'Event',
          'kind': 'Extension',
          'timestamp': 0,
          'extensionKind': kind,
          'extensionData': data,
        },
      },
    });
  }

  void _send(Map<String, Object?> message) {
    _responses.add(json.encode({'jsonrpc': '2.0', ...message}));
  }
}

void main() {
  late StringBuffer out;
  late StringBuffer err;
  late _FakeService service;

  setUp(() {
    out = StringBuffer();
    err = StringBuffer();
    service = _FakeService(_frames);
  });

  Future<int> run(List<String> arguments) {
    return FlameCommandRunner(
      out: out,
      err: err,
      connect: (_) async => service.connection,
    ).run(['stats', '--uri', _uri, '--duration', '0.01', ...arguments]);
  }

  test('prints the components, the images and the frames', () async {
    expect(await run([]), 0);
    expect(out.toString(), '''
components: 42
images: 2 (1 unused), 3.0 MB of 8.0 MB
fps: 50.0
frame time: 9.0 ms average, 12.0 ms worst
build time: 3.0 ms average, 6.0 ms worst
raster time: 4.0 ms average, 5.0 ms worst
''');
  });

  test('prints everything as JSON', () async {
    expect(await run(['--json']), 0);
    expect(json.decode(out.toString()), {
      'componentCount': 42,
      'images': {
        'sizeBytes': 3 * 1024 * 1024,
        'maxSizeBytes': 8 * 1024 * 1024,
        'entries': [
          {'key': 'player.png', 'sizeBytes': 2 * 1024 * 1024, 'retainCount': 2},
          {'key': 'enemy.png', 'sizeBytes': 1024 * 1024, 'retainCount': 0},
        ],
      },
      'frames': {
        'count': 3,
        'fps': 50.0,
        'totalTime': {'average': 9.0, 'worst': 12.0},
        'buildTime': {'average': 3.0, 'worst': 6.0},
        'rasterTime': {'average': 4.0, 'worst': 5.0},
      },
    });
  });

  test('reports when no frames were drawn', () async {
    service = _FakeService([]);
    expect(await run([]), 0);
    expect(out.toString(), endsWith('fps: no frames were drawn\n'));

    out.clear();
    service = _FakeService([]);
    expect(await run(['--json']), 0);
    expect(json.decode(out.toString()), containsPair('frames', null));
  });

  test('has no frames per second for a single frame', () async {
    service = _FakeService([_frames.first]);
    expect(await run([]), 0);
    expect(out.toString(), contains('fps: only one frame was drawn\n'));
    expect(out.toString(), contains('frame time: 9.0 ms average'));
  });

  test('evicts the unused images first', () async {
    expect(await run(['--evict-unused-images']), 0);
    expect(service.calls.first.$1, 'ext.flame_devtools.evictUnusedImages');
    expect(out.toString(), startsWith('Freed 1.5 KB of unused images.\n'));

    out.clear();
    service = _FakeService(_frames);
    expect(await run(['--evict-unused-images', '--json']), 0);
    expect(json.decode(out.toString()), containsPair('freedBytes', 1536));
  });

  test('keeps printing with --watch until the game stops', () async {
    service.samples = 2;
    expect(await run(['--watch']), ExitCode.unavailable.code);
    expect(out.toString(), '''
fps 50.0, frame time 9.0 ms average, 12.0 ms worst, components 42, images 2 (3.0 MB)
no frames were drawn, components 42, images 2 (3.0 MB)
''');
    expect(err.toString(), contains('The game is no longer running'));
  });

  test('rejects invalid options', () async {
    for (final duration in ['0', '-1', 'x', 'NaN']) {
      expect(await run(['--duration=$duration']), ExitCode.usage.code);
    }
    expect(await run(['--watch', '--json']), ExitCode.usage.code);
    expect(service.calls, isEmpty);
  });

  test('formats a number of bytes', () {
    expect(formatBytes(512), '512 B');
    expect(formatBytes(1536), '1.5 KB');
    expect(formatBytes(5 * 1024 * 1024), '5.0 MB');
  });
}
