import 'package:args/command_runner.dart';
import 'package:flame_cli/src/command_categories.dart';
import 'package:flame_cli/src/commands/flame_command.dart';
import 'package:flame_cli/src/flame_connection.dart';
import 'package:flame_cli/src/positional_arguments.dart';
import 'package:io/io.dart';

/// Pauses the game loop.
class PauseCommand(super.out, super.workingDirectory) extends FlameCommand {
  @override
  String get name => 'pause';

  @override
  String get category => CommandCategories.changing;

  @override
  String get description =>
      'Pause the game loop, so that snapshots are stable and the game can be '
      'stepped.';

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    await connection.setPaused(paused: true);
    writeResult({'paused': true}, 'Paused the game.');
    return ExitCode.success.code;
  }
}

/// Resumes the game loop.
class ResumeCommand(super.out, super.workingDirectory) extends FlameCommand {
  @override
  String get name => 'resume';

  @override
  String get category => CommandCategories.changing;

  @override
  String get description => 'Resume the game loop after it was paused.';

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    await connection.setPaused(paused: false);
    writeResult({'paused': false}, 'Resumed the game.');
    return ExitCode.success.code;
  }
}

/// Advances the paused game by a number of frames.
class StepCommand(super.out, super.workingDirectory)
    extends FlameCommand
    implements SuggestsArguments {
  this {
    argParser
      ..addOption(
        'time',
        abbr: 't',
        help: 'The time in seconds that passes in each frame.',
        defaultsTo: '0.016667',
      )
      ..addOption(
        'frames',
        abbr: 'n',
        help: 'The number of frames to step.',
        defaultsTo: '1',
      );
  }

  @override
  String get name => 'step';

  @override
  String get category => CommandCategories.changing;

  @override
  String get description =>
      'Advance the game by a number of frames, pausing it first if it is '
      'running.';

  @override
  String? suggestionFor(String argument) =>
      int.tryParse(argument) == null ? null : '--frames $argument';

  late double _time;
  late int _frames;

  @override
  void validate() {
    final time = double.tryParse(argResults!.option('time')!);
    if (time == null || !time.isFinite || time <= 0) {
      throw UsageException('--time has to be a positive number.', usage);
    }
    final frames = int.tryParse(argResults!.option('frames')!);
    if (frames == null || frames <= 0) {
      throw UsageException('--frames has to be a positive integer.', usage);
    }
    _time = time;
    _frames = frames;
  }

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    final wasPaused = await connection.getPaused();
    if (!wasPaused) {
      await connection.setPaused(paused: true);
      if (!jsonOutput) {
        out.writeln('Paused the game.');
      }
    }
    for (var i = 0; i < _frames; i++) {
      await connection.step(_time);
    }
    final seconds = (_time * _frames).toStringAsFixed(3);
    writeResult(
      {
        'paused': true,
        'wasPaused': wasPaused,
        'frames': _frames,
        'frameTime': _time,
        'totalTime': _time * _frames,
      },
      'Stepped $_frames ${_frames == 1 ? 'frame' : 'frames'}, $seconds '
      'seconds in total.',
    );
    return ExitCode.success.code;
  }
}

/// Shows or changes how fast the time passes in the running game.
class TimeScaleCommand(super.out, super.workingDirectory)
    extends FlameCommand
    implements TakesPositionalArguments {
  @override
  String get name => 'time-scale';

  @override
  String get category => CommandCategories.changing;

  @override
  String get description =>
      'Show or change how fast the time passes while the game runs, where 0.5 '
      'is half and 2 is twice the normal speed. A time scale that the game '
      'sets itself is multiplied with it, and it does not apply to step.';

  @override
  String get invocation => 'flame time-scale [<scale>]';

  double? _timeScale;

  @override
  void validate() {
    final rest = argResults!.rest;
    if (rest.isEmpty) {
      return;
    }
    final timeScale = rest.length == 1 ? double.tryParse(rest.single) : null;
    if (timeScale == null || !timeScale.isFinite || timeScale <= 0) {
      throw UsageException(
        'Pass one positive number as the time scale, or nothing to show it. '
        'Use `flame pause` to stop the time.',
        usage,
      );
    }
    _timeScale = timeScale;
  }

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    final timeScale = _timeScale;
    if (timeScale == null) {
      final current = await connection.getTimeScale();
      writeResult({'timeScale': current}, 'The time scale is $current.');
      return ExitCode.success.code;
    }
    await connection.setTimeScale(timeScale);
    writeResult({'timeScale': timeScale}, 'Set the time scale to $timeScale.');
    return ExitCode.success.code;
  }
}

/// Seeds the random numbers of the game.
class SeedCommand(super.out, super.workingDirectory)
    extends FlameCommand
    implements TakesPositionalArguments {
  @override
  String get name => 'seed';

  @override
  String get category => CommandCategories.changing;

  @override
  String get description =>
      'Seed the random numbers of the game, so that it plays out the same way '
      'every time. The game has to opt in with the HasRandomSeed mixin. Pause '
      'the game first and step it afterwards for a repeatable result.';

  @override
  String get invocation => 'flame seed <seed>';

  late int _seed;

  @override
  void validate() {
    final rest = argResults!.rest;
    final seed = rest.length == 1 ? int.tryParse(rest.single) : null;
    if (seed == null || seed < 0) {
      throw UsageException(
        'Pass one integer that is not negative as the seed.',
        usage,
      );
    }
    _seed = seed;
  }

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    await connection.setRandomSeed(_seed);
    writeResult({'seed': _seed}, 'Seeded the game with $_seed.');
    return ExitCode.success.code;
  }
}
