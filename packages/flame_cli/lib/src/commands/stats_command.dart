import 'package:args/command_runner.dart';
import 'package:flame_cli/src/command_categories.dart';
import 'package:flame_cli/src/commands/flame_command.dart';
import 'package:flame_cli/src/flame_cli_exception.dart';
import 'package:flame_cli/src/flame_connection.dart';
import 'package:flame_cli/src/frame_stats.dart';
import 'package:flame_cli/src/game_responses.dart';
import 'package:io/io.dart';
import 'package:vm_service/vm_service.dart' show EventStreams, RPCError;

/// Shows how many components the game has, what is in its image cache and how
/// fast the app draws its frames.
class StatsCommand(super.out, super.workingDirectory) extends FlameCommand {
  this {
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
            'Keep measuring, and print one line after every --duration until '
            'the game is stopped or Ctrl+C is pressed.',
      )
      ..addFlag(
        'evict-unused-images',
        negatable: false,
        help:
            'First evict the images that no component uses from the image '
            'cache, and show how many bytes that freed.',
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
    _duration = Duration(
      microseconds: (seconds * Duration.microsecondsPerSecond).round(),
    );
    if (_watch && jsonOutput) {
      throw UsageException('--watch cannot be combined with --json.', usage);
    }
  }

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    final freedBytes = argResults!.flag('evict-unused-images')
        ? await connection.evictUnusedImages()
        : null;
    if (freedBytes != null && !jsonOutput) {
      out.writeln('Freed ${formatBytes(freedBytes)} of unused images.');
    }

    final timings = <FrameTiming>[];
    final subscription = connection.service.onExtensionEvent.listen((event) {
      if (FrameTiming.tryParse(event) case final timing?) {
        timings.add(timing);
      }
    });
    try {
      await _listenToFrames(connection);
      do {
        timings.clear();
        await Future<void>.delayed(_duration);
        final frames = FrameStats.of(timings);
        final componentCount = await connection.getComponentCount();
        final images = await connection.getImageCache();
        if (_watch) {
          out.writeln(_formatLine(componentCount, images, frames));
        } else {
          writeResult(
            {
              'componentCount': componentCount,
              'images': images.toJson(),
              'frames': frames?.toJson(),
              'freedBytes': ?freedBytes,
            },
            _format(componentCount, images, frames),
          );
        }
      } while (_watch);
    } finally {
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
