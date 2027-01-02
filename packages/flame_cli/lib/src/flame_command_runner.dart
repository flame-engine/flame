import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:flame_cli/src/commands/camera_command.dart';
import 'package:flame_cli/src/commands/control_commands.dart';
import 'package:flame_cli/src/commands/create_command.dart';
import 'package:flame_cli/src/commands/debug_command.dart';
import 'package:flame_cli/src/commands/devtools_command.dart';
import 'package:flame_cli/src/commands/diff_command.dart';
import 'package:flame_cli/src/commands/eval_command.dart';
import 'package:flame_cli/src/commands/flame_command.dart';
import 'package:flame_cli/src/commands/game_loop_commands.dart';
import 'package:flame_cli/src/commands/games_command.dart';
import 'package:flame_cli/src/commands/input_commands.dart';
import 'package:flame_cli/src/commands/inspect_command.dart';
import 'package:flame_cli/src/commands/logs_command.dart';
import 'package:flame_cli/src/commands/mcp_command.dart';
import 'package:flame_cli/src/commands/overlay_commands.dart';
import 'package:flame_cli/src/commands/run_command.dart';
import 'package:flame_cli/src/commands/set_command.dart';
import 'package:flame_cli/src/commands/snapshot_command.dart';
import 'package:flame_cli/src/commands/stats_command.dart';
import 'package:flame_cli/src/commands/status_command.dart';
import 'package:flame_cli/src/commands/tree_command.dart';
import 'package:flame_cli/src/commands/wait_command.dart';
import 'package:flame_cli/src/commands/widget_commands.dart';
import 'package:flame_cli/src/flame_cli_exception.dart';
import 'package:flame_cli/src/flame_connection.dart';
import 'package:flame_cli/src/json_output.dart';
import 'package:flame_cli/src/positional_arguments.dart';
import 'package:io/io.dart';

/// The runner of the `flame` command, which returns the exit code instead of
/// throwing when a command fails.
///
/// The message of a failure is printed to the standard error, unless the
/// command was called with `--json`. Then the failure is printed as the
/// [JsonError] object to the standard output instead, so that the standard
/// output of a command with `--json` always holds exactly one JSON value.
class FlameCommandRunner({
  StringSink? out,
  StringSink? err,
  Directory? workingDirectory,
  ProcessStarter? startProcess,
  GameConnector? connect,
  Stream<List<int>>? input,
  WaitClock? waitClock,
}) extends CommandRunner<int> {
  this
    : super(
        'flame',
        'Create Flame games, and launch, observe, change and play the ones '
            'that are running in debug mode.',
      ) {
    final output = _out;
    final directory = workingDirectory ?? Directory.current;
    addCommand(
      CreateCommand(output, directory, startProcess: startProcess, err: err),
    );
    addCommand(
      RunCommand(
        directory,
        startProcess: startProcess,
        input: input,
        out: out,
        err: err,
      ),
    );
    addCommand(ReloadCommand(output, directory));
    addCommand(RestartCommand(output, directory));
    addCommand(StopCommand(output, directory));
    addCommand(StatusCommand(output, directory, connect: connect));
    addCommand(LogsCommand(output, directory));
    addCommand(
      DevToolsCommand(
        directory,
        startProcess: startProcess,
        connect: connect,
        out: out,
        err: err,
      ),
    );
    addCommand(GamesCommand(output, directory));
    addCommand(SnapshotCommand(output, directory));
    addCommand(TreeCommand(output, directory));
    addCommand(InspectCommand(output, directory));
    addCommand(StatsCommand(output, directory, _err));
    addCommand(WidgetsCommand(output, directory));
    addCommand(EvalCommand(output, directory));
    addCommand(
      WaitCommand(output, directory, connect: connect, clock: waitClock),
    );
    addCommand(SetCommand(output, directory));
    addCommand(CameraCommand(output, directory));
    addCommand(PauseCommand(output, directory));
    addCommand(ResumeCommand(output, directory));
    addCommand(StepCommand(output, directory));
    addCommand(DebugCommand(output, directory));
    addCommand(OverlaysCommand(output, directory));
    addCommand(OverlayCommand(output, directory));
    addCommand(InputCommand(output, directory));
    addCommand(WidgetCommand(output, directory));
    addCommand(DiffCommand(output, directory));
    addCommand(
      McpCommand(
        output,
        directory,
        startProcess: startProcess,
        connect: connect,
        input: input,
      ),
    );
  }

  final StringSink _out = out ?? stdout;
  final StringSink _err = err ?? stderr;

  /// Connects the commands to the running game.
  final GameConnector connect = connect ?? FlameConnection.connect;

  bool? _jsonOutput;

  @override
  Future<int> run(Iterable<String> args) async {
    _jsonOutput = null;
    try {
      return await super.run(args) ?? ExitCode.success.code;
    } on UsageException catch (error) {
      if (_isJsonOutput(args)) {
        _out.writeln(
          toJsonOutput(JsonError(error.message, ExitCode.usage).toJson()),
        );
      } else {
        _err
          ..writeln(error.message)
          ..writeln()
          ..writeln(error.usage);
      }
      return ExitCode.usage.code;
    } on FlameCliException catch (error) {
      if (_isJsonOutput(args)) {
        _out.writeln(
          toJsonOutput(JsonError(error.message, error.exitCode).toJson()),
        );
      } else {
        _err.writeln(error.message);
      }
      return error.exitCode.code;
    }
  }

  @override
  ArgResults parse(Iterable<String> args) => super.parse(
    args.firstOrNull == 'input' ? _protectNegativePositions(args) : args,
  );

  /// Keeps positions like `-870,30`, which are common in the world, from being
  /// parsed as options, by putting a space in front of them. It is ignored when
  /// the number is parsed.
  ///
  /// The value of an option is not parsed as one, so it is left as it is.
  List<String> _protectNegativePositions(Iterable<String> args) {
    final position = RegExp(r'^-[\d.]+,');
    final options =
        commands['input']!.subcommands[args.elementAtOrNull(1)]?.argParser;
    bool takesValue(String arg) {
      final option = arg.startsWith('--')
          ? options?.options[arg.substring(2)]
          : arg.length == 2 && arg.startsWith('-')
          ? options?.findByAbbreviation(arg[1])
          : null;
      return option != null && !option.isFlag;
    }

    final result = <String>[];
    var isValue = false;
    for (final arg in args) {
      result.add(!isValue && position.hasMatch(arg) ? ' $arg' : arg);
      isValue = !isValue && takesValue(arg);
    }
    return result;
  }

  @override
  Future<int?> runCommand(ArgResults topLevelResults) {
    var results = topLevelResults;
    for (var command = results.command; command != null;) {
      results = command;
      command = command.command;
    }
    _jsonOutput = results.options.contains(jsonFlag) && results.flag(jsonFlag);
    _checkUnexpectedArguments(topLevelResults);
    return super.runCommand(topLevelResults);
  }

  /// Throws a [UsageException] if the command was called with positional
  /// arguments and isn't one that [TakesPositionalArguments].
  void _checkUnexpectedArguments(ArgResults topLevelResults) {
    var results = topLevelResults;
    final names = [executableName];
    var isHelp = results.flag('help');
    Command<int>? command;
    for (var next = results.command; next != null; next = next.command) {
      results = next;
      final name = results.name!;
      command = (command?.subcommands ?? commands)[name]!;
      names.add(name);
      isHelp |= results.options.contains('help') && results.flag('help');
    }
    final arguments = results.rest;
    // An unknown command or a missing subcommand is reported by the super
    // class.
    if (command == null ||
        command.subcommands.isNotEmpty ||
        command is TakesPositionalArguments ||
        arguments.isEmpty ||
        isHelp) {
      return;
    }

    final noun = arguments.length == 1 ? 'argument' : 'arguments';
    final message =
        'Unexpected $noun for `${names.join(' ')}`: ${arguments.join(' ')}';
    final suggestion = arguments.length == 1
        ? _suggestionFor(command, arguments.single)
        : null;
    command.usageException(
      suggestion == null ? message : '$message\nDid you mean `$suggestion`?',
    );
  }

  /// What was probably meant with the unexpected [argument] of [command].
  String? _suggestionFor(Command<int> command, String argument) {
    if (argument.contains('://') &&
        command.argParser.options.containsKey('uri')) {
      return '--uri $argument';
    }
    return command is SuggestsArguments
        ? command.suggestionFor(argument)
        : null;
  }

  /// Whether the command was called with `--json`, which is known from the
  /// parsed arguments once they could be parsed, and is otherwise looked up
  /// in the raw [args], to also report invalid arguments as JSON.
  bool _isJsonOutput(Iterable<String> args) {
    return _jsonOutput ??
        args.takeWhile((arg) => arg != '--').contains('--$jsonFlag');
  }
}
