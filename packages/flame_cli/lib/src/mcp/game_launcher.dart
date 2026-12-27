import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flame_cli/src/commands/flame_command.dart';
import 'package:flame_cli/src/commands/run_command.dart';
import 'package:flame_cli/src/flame_command_runner.dart';
import 'package:io/io.dart';

/// The outcome of [GameLauncher.launch].
class const LaunchResult(
  /// The result of `flame status` when the game runs, otherwise the output of
  /// the `flame run` that failed.
  final String text, {
  required final bool isError,
});

/// Runs games with `flame run` in the background of this process, and stops
/// the ones that are left in [dispose].
class GameLauncher(
  final Directory workingDirectory, {
  ProcessStarter? startProcess,
  final GameConnector? connect,

  /// How often a starting game is checked.
  final Duration pollInterval = const Duration(milliseconds: 500),

  /// How long a game gets to quit on its own before its process is killed.
  final Duration stopTimeout = const Duration(seconds: 5),
}) {
  final ProcessStarter _startProcess = startProcess ?? Process.start;
  final _games = <_Game>{};
  bool _disposed = false;

  /// Starts the game with `flame run` and the [arguments], and waits until it
  /// is reachable, or until [timeout] while it keeps starting in the
  /// background.
  Future<LaunchResult> launch(
    List<String> arguments, {
    required Duration timeout,
  }) async {
    final game = _Game();
    _games.add(game);
    final runner = FlameCommandRunner(
      out: game.output,
      err: game.output,
      workingDirectory: workingDirectory,
      startProcess:
          (
            executable,
            arguments, {
            workingDirectory,
            runInShell = false,
            mode = ProcessStartMode.normal,
          }) async {
            final process = await _startProcess(
              executable,
              arguments,
              workingDirectory: workingDirectory,
              runInShell: runInShell,
              mode: mode,
            );
            game.process = process;
            if (_disposed) {
              process.kill();
            }
            return process;
          },
    );
    int? exitCode;
    game.done = runner
        .run(['run', ...arguments])
        .then<void>(
          (code) => exitCode = code,
          onError: (Object error) {
            game.output.writeln(error);
            exitCode = ExitCode.software.code;
          },
        )
        .whenComplete(() => _games.remove(game));

    final stopwatch = Stopwatch()..start();
    while (true) {
      await Future.any([game.done, Future<void>.delayed(pollInterval)]);
      if (exitCode != null) {
        return LaunchResult(
          'The game exited with $exitCode:\n${game.output}',
          isError: true,
        );
      }

      final status = await _status(game);
      if (status != null && status['reachable'] == true) {
        return LaunchResult(json.encode(status), isError: false);
      }
      if (stopwatch.elapsed >= timeout) {
        return const LaunchResult(
          'The game is still starting in the background. Use the status tool '
          'to check when it is reachable, and the logs tool to see its '
          'output.',
          isError: false,
        );
      }
    }
  }

  /// The status of [game], or null as long as its `flame run` doesn't answer.
  Future<Map<String, Object?>?> _status(_Game game) async {
    final out = StringBuffer();
    await FlameCommandRunner(
      out: out,
      err: StringBuffer(),
      workingDirectory: workingDirectory,
      connect: connect,
    ).run(['status', '--json']);
    final status = json.decode(out.toString()) as Map<String, Object?>;
    // Several games of the project can be running or starting at once.
    return (status['instances']! as List)
        .cast<Map<String, Object?>>()
        .where((instance) => instance['processId'] == game.process?.pid)
        .firstOrNull;
  }

  /// Stops the games that are still running, and waits until they have
  /// exited.
  Future<void> dispose() async {
    _disposed = true;
    await Future.wait([for (final game in _games.toList()) _stop(game)]);
  }

  Future<void> _stop(_Game game) async {
    final process = game.process;
    try {
      process?.stdin.writeln('q');
      await process?.stdin.flush();
    } on Object {
      // The process has already stopped reading, so it is exiting.
    }
    await game.done.timeout(
      stopTimeout,
      onTimeout: () async {
        process?.kill();
        await game.done;
      },
    );
  }
}

class _Game() {
  final output = _TailBuffer();
  late final Future<void> done;
  Process? process;
}

/// Keeps the end of what was written to it, since a game can print for hours
/// and everything is in its log file too.
class _TailBuffer() implements StringSink {
  static const _maxLength = 10000;

  String _text = '';

  @override
  void write(Object? object) {
    final text = '$_text$object';
    _text = text.length > _maxLength
        ? text.substring(text.length - _maxLength)
        : text;
  }

  @override
  void writeln([Object? object = '']) => write('$object\n');

  @override
  void writeAll(Iterable<Object?> objects, [String separator = '']) {
    write(objects.join(separator));
  }

  @override
  void writeCharCode(int charCode) => write(String.fromCharCode(charCode));

  @override
  String toString() => _text;
}
