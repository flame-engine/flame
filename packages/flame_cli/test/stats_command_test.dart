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

  final listening = Completer<void>();
  void Function()? onCount;

  int? currentGame;
  int? secondGame;
  String isolate = 'isolates/1';

  void sendFrames(Iterable<Map<String, int>> batch) {
    for (final frame in batch) {
      _sendEvent('Flutter.Frame', frame);
    }
  }

  Future<void> stop() async {
    await _responses.close();
  }

  late final connection = FlameConnection.withService(
    _uri,
    VmService(_responses.stream, _answer),
    'isolates/1',
    {
      if (currentGame != null) 'ext.flame_devtools.getGames',
      'ext.flame_devtools.getComponentCount',
      'ext.flame_devtools.getImageCache',
      'ext.flame_devtools.evictUnusedImages',
    },
  );

  void _answer(String message) {
    final request = json.decode(message) as Map<String, dynamic>;
    final method = request['method'] as String;
    calls.add((method, request['params'] as Map<String, dynamic>? ?? {}));
    if (method == 'ext.flame_devtools.getComponentCount') {
      if (calls.where((call) => call.$1 == method).length > samples) {
        unawaited(stop());
        return;
      }
      onCount?.call();
    }
    if (method == 'ext.flame_devtools.getGames' &&
        secondGame != null &&
        calls.last.$2['game'] == 'Example') {
      _send({
        'id': request['id'],
        'error': {'code': -32000, 'message': 'Multiple games named Example'},
      });
      return;
    }
    _send({
      'id': request['id'],
      'result': switch (method) {
        'ext.flame_devtools.getGames' => {
          'games': [
            {'id': currentGame, 'type': 'Example', 'current': true},
            if (secondGame != null)
              {'id': secondGame, 'type': 'Example', 'current': false},
          ],
        },
        'streamListen' => {'type': 'Success'},
        'ext.flame_devtools.getComponentCount' => {'component_count': 42},
        'ext.flame_devtools.getImageCache' => _imageCache,
        'ext.flame_devtools.evictUnusedImages' => {'freed_bytes': 1536},
        _ => throw UnimplementedError(method),
      },
    });
    if (method == 'streamListen') {
      _sendEvent('Flutter.FrameworkInitialization', {});
      sendFrames(frames);
      listening.complete();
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
          'isolate': {'type': '@Isolate', 'id': isolate},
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

  Future<int> run(List<String> arguments, {String duration = '0.05'}) {
    return FlameCommandRunner(
      out: out,
      err: err,
      connect: (_) async => service.connection,
    ).run(['stats', '--uri', _uri, '--duration', duration, ...arguments]);
  }

  test('includes a slow frame delivered after the first 150 ms', () async {
    service = _FakeService([_frames.first]);
    final result = run(['--json']);
    await service.listening.future;
    await Future<void>.delayed(const Duration(milliseconds: 440));
    service.sendFrames([
      {..._frames.last, 'elapsed': 400000},
      {..._frames.last, 'startTime': 540000},
    ]);
    expect(await result, 0);
    final data = json.decode(out.toString()) as Map<String, dynamic>;
    final frames = data['frames'] as Map<String, dynamic>;
    expect(frames['totalTime'], containsPair('worst', 400.0));
    expect(data, isNot(contains('warning')));
  });

  test('keeps watching when another game has the same type', () async {
    service
      ..currentGame = 7
      ..samples = 2
      ..onCount = () => service.secondGame = 8;
    expect(
      await run(['--game', 'Example', '--watch']),
      ExitCode.unavailable.code,
    );
    expect(const LineSplitter().convert(out.toString()), hasLength(2));
    expect(err.toString(), contains('The game is no longer running'));
  });

  test('warns on timeout and reports late frames in watch mode', () async {
    service = _FakeService([_frames.first])..samples = 2;
    service.onCount = () {
      service.onCount = null;
      service.sendFrames([
        {..._frames[1], 'elapsed': 400000},
      ]);
    };
    expect(await run(['--watch']), ExitCode.unavailable.code);
    expect(err.toString(), contains('incomplete'));
    expect(err.toString(), contains('late frame'));
  });

  test('ignores frames from a different isolate', () async {
    service.isolate = 'isolates/2';
    expect(await run(['--json']), 0);
    expect(json.decode(out.toString()), containsPair('frames', null));
  });

  for (final game in [null, 'Example']) {
    test('pins the game id during queries (selector $game)', () async {
      service
        ..currentGame = 7
        ..onCount = () => service.currentGame = 8;
      expect(
        await run([
          if (game != null) ...['--game', game],
          '--evict-unused-images',
        ]),
        0,
      );
      for (final method in [
        'evictUnusedImages',
        'getComponentCount',
        'getImageCache',
      ]) {
        final call = service.calls.singleWhere(
          (c) => c.$1 == 'ext.flame_devtools.$method',
        );
        expect(call.$2['game'], '7');
      }
      expect(err.toString(), contains('game changed'));
    });
  }

  test('skips backed-up intervals while counting components', () async {
    service = _FakeService(_frames.take(2).toList())..samples = 2;
    service.onCount = () {
      service.onCount = null;
      service.sendFrames([
        for (var i = 2; i <= 10; i++)
          {
            ..._frames.last,
            'startTime': 100000 + i * 20000,
            'elapsed': i * 1000,
          },
      ]);
    };
    expect(await run(['--watch'], duration: '0.02'), ExitCode.unavailable.code);
    expect(err.toString(), contains('Skipped 8'));
    expect(
      const LineSplitter().convert(out.toString()).last,
      contains('frame time 9.0 ms average'),
    );
  });

  test('marks stats as potentially destructive for MCP clients', () {
    final stats = commandTools.singleWhere((tool) => tool.name == 'stats');
    expect(stats.toTool().toolAnnotations?.destructiveHint, isTrue);
  });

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
      'warning': 'Frame data may be incomplete after the 500 ms wait.',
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

  test('splits a late batch at the frame start on the boundary', () async {
    service = _FakeService([_frames.first])..samples = 2;
    final result = run(['--watch'], duration: '0.04');
    await service.listening.future;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    service.sendFrames(_frames.skip(1));
    expect(await result, ExitCode.unavailable.code);
    expect(out.toString(), '''
fps 50.0, frame time 7.5 ms average, 9.0 ms worst, components 42, images 2 (3.0 MB)
fps only one frame was drawn, frame time 12.0 ms average, 12.0 ms worst, components 42, images 2 (3.0 MB)
''');
  });

  test('keeps frames received while counting components', () async {
    service = _FakeService([_frames.first])..samples = 2;
    service.onCount = () {
      service.onCount = null;
      service.sendFrames(_frames.skip(1));
    };
    final result = await run(['--watch'], duration: '0.02');
    expect(result, ExitCode.unavailable.code);
    final lines = const LineSplitter().convert(out.toString());
    expect(lines, hasLength(2));
    expect(lines.first, contains('frame time 9.0 ms average'));
    expect(lines.last, contains('frame time 6.0 ms average'));
  });

  test('waits for the first batch even for a very short sample', () async {
    service = _FakeService([]);
    final result = run(['--json'], duration: '0.01');
    await service.listening.future;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    service.sendFrames(_frames);
    expect(await result, 0);
    final data = json.decode(out.toString()) as Map<String, dynamic>;
    expect(data['frames'], containsPair('count', 1));
  });

  test('stops a long wait as soon as the game closes', () async {
    final result = run(['--watch'], duration: '3600');
    await service.listening.future;
    await Future<void>.delayed(Duration.zero);
    await service.stop();
    expect(
      await result.timeout(const Duration(seconds: 2)),
      ExitCode.unavailable.code,
    );
    expect(service.calls.single.$1, 'streamListen');
    expect(err.toString(), contains('The game is no longer running'));
  });

  test('reports duration overflow as a JSON usage error', () async {
    expect(await run(['--json'], duration: '1e308'), ExitCode.usage.code);
    expect(json.decode(out.toString()), {
      'error': {
        'message': '--duration is too large.',
        'exitCode': ExitCode.usage.code,
        'kind': 'usage',
      },
    });
    expect(service.calls, isEmpty);
  });

  test('rejects invalid options', () async {
    for (final duration in ['0', '-1', 'x', 'NaN', '1e20']) {
      expect(await run([], duration: duration), ExitCode.usage.code);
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
