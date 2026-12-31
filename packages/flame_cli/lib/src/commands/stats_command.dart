import 'dart:async';
import 'dart:collection';

import 'package:args/command_runner.dart';
import 'package:flame_cli/src/command_categories.dart';
import 'package:flame_cli/src/commands/flame_command.dart';
import 'package:flame_cli/src/flame_cli_exception.dart';
import 'package:flame_cli/src/flame_connection.dart';
import 'package:flame_cli/src/frame_stats.dart';
import 'package:flame_cli/src/game_responses.dart';
import 'package:flame_cli/src/selected_game_connection.dart';
import 'package:io/io.dart';
import 'package:vm_service/vm_service.dart' show EventStreams, RPCError;

/// Shows how many components the game has, what is in its image cache and how
/// fast the app draws its frames.
class StatsCommand(super.out, super.workingDirectory, final StringSink _err)
    extends FlameCommand {
  this : super(hasGameOption: false) {
    // Resolve even a type selector to an id before making any game queries.
    addGameOption(argParser);
    argParser
      ..addOption(
        'duration',
        abbr: 'd',
        help: 'The number of seconds to measure the frames for.',
        defaultsTo: '1',
      )
      ..addFlag(
        'watch',
        abbr: 'w',
        negatable: false,
        help:
            'Keep measuring, and print one line per sample until '
            'the game is stopped or Ctrl+C is pressed.',
      )
      ..addFlag(
        'evict-unused-images',
        negatable: false,
        help:
            'First evict images with a retain count of zero after their '
            'grace period, and show how many bytes that freed.',
      );
  }

  @override
  String get name => 'stats';

  @override
  String get category => CommandCategories.observing;

  @override
  String get description =>
      'Show the number of components, the size of the image cache, the frames '
      'per second and the frame times of the game.';

  late Duration _duration;

  bool get _watch => argResults!.flag('watch');

  @override
  void validate() {
    final seconds = double.tryParse(argResults!.option('duration')!);
    if (seconds == null || !seconds.isFinite || seconds <= 0) {
      throw UsageException(
        '--duration has to be a positive number of seconds.',
        usage,
      );
    }
    final micros = seconds * Duration.microsecondsPerSecond;
    if (!micros.isFinite || micros > 0x7fffffffffffffff) {
      throw UsageException('--duration is too large.', usage);
    }
    _duration = Duration(microseconds: micros < 1 ? 1 : micros.round());
    if (_watch && jsonOutput) {
      throw UsageException('--watch cannot be combined with --json.', usage);
    }
  }

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    final selector = argResults!.option('game');
    final selected = selector == null
        ? connection
        : SelectedGameConnection(connection, selector);
    Future<int> currentGameId(FlameConnection source) async {
      final games = await source.getGames();
      final game = games.where((game) => game.isCurrent).firstOrNull;
      if (game == null) {
        throw const FlameCliException(
          'No current game to measure.',
          exitCode: ExitCode.unavailable,
        );
      }
      return game.id;
    }

    final id = selector != null || connection.supports('getGames')
        ? await currentGameId(selected)
        : null;
    final target = id == null
        ? connection
        : SelectedGameConnection(connection, id.toString());
    final observed = selector == null ? connection : target;
    var warnedAboutChange = false;
    final freedBytes = argResults!.flag('evict-unused-images')
        ? await target.evictUnusedImages()
        : null;
    if (freedBytes != null && !jsonOutput) {
      out.writeln('Freed ${formatBytes(freedBytes)} of unused images.');
    }

    final samples = _FrameSamples(_duration, _err);
    unawaited(connection.service.onDone.then((_) => samples.close()));
    final subscription = connection.service.onExtensionEvent.listen(
      (event) {
        if (event.isolate?.id != connection.isolateId) {
          return;
        }
        if (FrameTiming.tryParse(event) case final timing?) {
          samples.add(timing);
        }
      },
      onDone: samples.close,
    );
    try {
      await _listenToFrames(connection);
      do {
        final (frames, warning) = await samples.next();
        final componentCount = await target.getComponentCount();
        final images = await target.getImageCache();
        if (id != null &&
            !warnedAboutChange &&
            await currentGameId(observed) != id) {
          _err.writeln('The selected game changed. Still measuring game $id.');
          warnedAboutChange = true;
        }
        if (_watch) {
          out.writeln(_formatLine(componentCount, images, frames));
        } else {
          writeResult(
            {
              'componentCount': componentCount,
              'images': images.toJson(),
              'frames': frames?.toJson(),
              'warning': ?warning,
              'freedBytes': ?freedBytes,
            },
            _format(componentCount, images, frames),
          );
        }
      } while (_watch);
    } finally {
      samples.close();
      await subscription.cancel();
    }
    return ExitCode.success.code;
  }

  Future<void> _listenToFrames(FlameConnection connection) async {
    try {
      await connection.service.streamListen(EventStreams.kExtension);
    } on RPCError catch (error, stackTrace) {
      Error.throwWithStackTrace(
        FlameCliException(
          'Could not listen to the frames of the game: ${error.message}',
          exitCode: ExitCode.unavailable,
        ),
        stackTrace,
      );
    }
  }
}

/// Keeps listening between samples, including while the game answers queries.
class _FrameSamples(final Duration duration, final StringSink err) {
  int _skipped = 0;
  final _pending = Queue<FrameTiming>();
  final _clock = Stopwatch();
  Duration? _origin;
  late Duration _end = duration;
  bool _closed = false;
  Completer<void>? _waiting;
  Timer? _timer;

  void add(FrameTiming frame) {
    if (_origin == null) {
      // Local elapsed time zero corresponds to the first engine timestamp.
      // Only the idle timeout uses this estimate of the engine clock.
      _origin = frame.start;
      _clock
        ..reset()
        ..start();
      _end = duration;
    }
    final offset = frame.start - _origin!;
    if (offset < _end - duration) {
      err.writeln('Dropped a late frame from a previous interval.');
      return;
    }
    if (_end > duration) {
      _catchUp(offset);
    }
    _pending.add(frame);
    if (offset >= _end) {
      _wake();
    }
  }

  // Keep the latest completed interval and the one still being drawn.
  void _catchUp(Duration offset) {
    final behind = (offset - _end).inMicroseconds ~/ duration.inMicroseconds;
    if (behind <= 0) {
      return;
    }
    _skipped += behind;
    _end += duration * behind;
    while (_pending.isNotEmpty &&
        _pending.first.start - _origin! < _end - duration) {
      _pending.removeFirst();
    }
  }

  void close() {
    _closed = true;
    _wake();
  }

  void _wake() {
    _timer?.cancel();
    _waiting?.complete();
    _waiting = null;
  }

  Future<(FrameStats?, String?)> next() async {
    String? warning;
    _clock.start();
    // Flutter reports frames in order, in batches about 100 ms apart.
    // A frame at or beyond the end closes the interval. Allow time for
    // a slow frame and its batch, but stop waiting if the game pauses.
    const grace = Duration(milliseconds: 500);
    if (_end > duration) {
      if (_pending.isNotEmpty) {
        _catchUp(_pending.last.start - _origin!);
      }
      _catchUp(_clock.elapsed - grace);
    }
    while (!_closed) {
      if (_pending.isNotEmpty && _pending.last.start - _origin! >= _end) {
        break;
      }
      final remaining = _end - _clock.elapsed;
      if (remaining <= -grace) {
        warning =
            'Frame data may be incomplete after the '
            '${grace.inMilliseconds} ms wait.';
        err.writeln(warning);
        break;
      }
      // Limit individual timers so adding the grace cannot overflow.
      const day = Duration(days: 1);
      final delay = remaining > day ? day : remaining + grace;
      final waiting = Completer<void>();
      _waiting = waiting;
      _timer = Timer(delay, _wake);
      await waiting.future;
    }
    if (_closed) {
      throw const FlameCliException(
        'The game is no longer running, the connection to it was closed.',
        exitCode: ExitCode.unavailable,
      );
    }

    if (_skipped > 0) {
      err.writeln('Skipped $_skipped measurement intervals.');
      _skipped = 0;
    }
    final timings = <FrameTiming>[];
    while (_pending.isNotEmpty && _pending.first.start - _origin! < _end) {
      timings.add(_pending.removeFirst());
    }
    _end += duration;
    return (FrameStats.of(timings), warning);
  }
}

String _format(int componentCount, ImageCache images, FrameStats? frames) {
  final unused = images.entries.where((entry) => entry.retainCount == 0).length;
  final limit = switch (images.maxSizeBytes) {
    null => '',
    final maxSizeBytes => ' of ${formatBytes(maxSizeBytes)}',
  };
  final size = '${formatBytes(images.sizeBytes)}$limit';
  return [
    'components: $componentCount',
    'images: ${images.entries.length} ($unused unused), $size',
    if (frames == null)
      'fps: no frames were drawn'
    else ...[
      'fps: ${_formatFps(frames)}',
      'frame time: ${frames.total}',
      'build time: ${frames.build}',
      'raster time: ${frames.raster}',
    ],
  ].join('\n');
}

String _formatLine(int componentCount, ImageCache images, FrameStats? frames) {
  return [
    if (frames == null)
      'no frames were drawn'
    else ...[
      'fps ${_formatFps(frames)}',
      'frame time ${frames.total}',
    ],
    'components $componentCount',
    'images ${images.entries.length} (${formatBytes(images.sizeBytes)})',
  ].join(', ');
}

String _formatFps(FrameStats frames) =>
    frames.fps?.toStringAsFixed(1) ?? 'only one frame was drawn';

/// Formats a number of [bytes] with a unit that fits its size, for example
/// `1.5 MB`.
String formatBytes(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
