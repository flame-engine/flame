import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:flame_cli/src/command_categories.dart';
import 'package:flame_cli/src/flame_cli_exception.dart';
import 'package:flame_cli/src/json_output.dart';
import 'package:flame_cli/src/positional_arguments.dart';
import 'package:flame_cli/src/project_files.dart';
import 'package:flame_cli/src/run_instance.dart';
import 'package:io/io.dart';

/// Prints the output of the `flutter run` that `flame run` started.
class LogsCommand(
  @override final StringSink out,
  final Directory workingDirectory,
) extends Command<int> with JsonOutput implements SuggestsArguments {
  this {
    argParser
      ..addOption(
        'lines',
        abbr: 'n',
        help: 'The number of lines from the end of the log to print.',
        defaultsTo: '100',
      )
      ..addFlag(
        'follow',
        abbr: 'f',
        negatable: false,
        help:
            'Keep printing new output until the game is stopped or Ctrl+C is '
            'pressed.',
      );
    argParser.addOption(
      instanceOption,
      help:
          'The name of the instance of the project to print the output of, '
          'which is the one started last by default. It does not have to be '
          'running anymore.',
    );
    addJsonFlag(argParser);
  }

  @override
  String get name => 'logs';

  @override
  String get category => CommandCategories.launching;

  @override
  String get description =>
      'Print the output of the game, which has to have been started with '
      '`flame run`. The log is kept after the game has stopped.';

  @override
  String? suggestionFor(String argument) =>
      int.tryParse(argument) == null ? null : '--lines $argument';

  @override
  Future<int> run() async {
    final lines = int.tryParse(argResults!.option('lines')!);
    if (lines == null || lines < 0) {
      throw UsageException('--lines has to be a non-negative integer.', usage);
    }
    final follow = argResults!.flag('follow');
    if (follow && jsonOutput) {
      throw UsageException('--follow cannot be combined with --json.', usage);
    }

    final instanceName = argResults!.option(instanceOption);
    final instance = instanceName == null
        ? null
        : findInstanceWithLog(workingDirectory, instanceName);
    final logFile = instanceName == null
        ? findProjectFile(workingDirectory, logFileName)
        : instance?.logFile;
    if (logFile == null) {
      throw FlameCliException(
        instanceName == null
            ? 'No log was found. Start the game with `flame run` to record '
                  'its output.'
            : 'No log of an instance called $instanceName was found.',
        exitCode: ExitCode.unavailable,
      );
    }

    final content = logFile.readAsStringSync();
    final allLines = const LineSplitter().convert(content);
    final start = allLines.length > lines ? allLines.length - lines : 0;
    final lastLines = allLines.skip(start).toList();
    if (jsonOutput) {
      out.writeln(
        toJsonOutput({'path': logFile.absolute.path, 'lines': lastLines}),
      );
      return ExitCode.success.code;
    }
    for (final line in lastLines) {
      out.writeln(line);
    }

    if (follow) {
      await _follow(
        logFile,
        content.length,
        portFile:
            instance?.controlPortFile ??
            projectFile(logFile.parent.parent.parent, controlPortFileName),
      );
    }
    return ExitCode.success.code;
  }

  /// Prints what is added to [logFile] until [portFile] is removed, which
  /// happens when the game is stopped.
  Future<void> _follow(
    File logFile,
    int position, {
    required File portFile,
  }) async {
    var offset = position;
    while (portFile.existsSync()) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      final int length;
      try {
        length = logFile.lengthSync();
      } on FileSystemException {
        // The instance has stopped, and another one took its name.
        return;
      }
      if (length > offset) {
        final stream = logFile.openRead(offset, length);
        await for (final chunk in stream.transform(utf8.decoder)) {
          out.write(chunk);
        }
        offset = length;
      }
    }
  }
}
