import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:flame_cli/src/command_categories.dart';
import 'package:flame_cli/src/flame_cli_exception.dart';
import 'package:flame_cli/src/positional_arguments.dart';
import 'package:flame_cli/src/project_files.dart';
import 'package:flame_cli/src/run_controller.dart';
import 'package:flame_cli/src/run_instance.dart';
import 'package:io/io.dart';

/// Starts a process, with the same signature as [Process.start].
typedef ProcessStarter = Future<Process> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  bool runInShell,
  ProcessStartMode mode,
});

/// Starts `flutter` with [arguments] through [startProcess], and turns a
/// failure to start it into a [FlameCliException] that tells the user to
/// install Flutter.
Future<Process> startFlutter(
  ProcessStarter startProcess,
  List<String> arguments, {
  required Directory workingDirectory,
}) {
  return _startTool(
    startProcess,
    'flutter',
    arguments,
    workingDirectory: workingDirectory,
    installHint: 'Make sure that Flutter is installed and on your PATH.',
  );
}

/// Starts `dart` with [arguments] through [startProcess], and turns a
/// failure to start it into a [FlameCliException] that tells the user to
/// install the Dart SDK.
Future<Process> startDart(
  ProcessStarter startProcess,
  List<String> arguments, {
  required Directory workingDirectory,
}) {
  return _startTool(
    startProcess,
    'dart',
    arguments,
    workingDirectory: workingDirectory,
    installHint: 'Make sure that the Dart SDK is installed and on your PATH.',
  );
}

Future<Process> _startTool(
  ProcessStarter startProcess,
  String executable,
  List<String> arguments, {
  required Directory workingDirectory,
  required String installHint,
}) async {
  try {
    return await startProcess(
      executable,
      arguments,
      workingDirectory: workingDirectory.path,
      runInShell: Platform.isWindows,
      mode: ProcessStartMode.normal,
    );
  } on ProcessException catch (error, stackTrace) {
    Error.throwWithStackTrace(
      FlameCliException(
        'Could not start `$executable ${arguments.first}`: ${error.message}\n'
        '$installHint',
        exitCode: ExitCode.unavailable,
      ),
      stackTrace,
    );
  }
}

/// Writes the standard output and error of [process] to [out] and [err]
/// until both are closed.
Future<void> forwardOutput(Process process, StringSink out, StringSink err) {
  return Future.wait([
    utf8.decoder.bind(process.stdout).forEach(out.write),
    utf8.decoder.bind(process.stderr).forEach(err.write),
  ]);
}

/// Runs the game with `flutter run` and writes the Dart VM Service URI of the
/// game to a file in the project, so that the other commands can find the game
/// without the `--uri` option.
///
/// The output of `flutter run` is also written to the log file of the project
/// for the `logs` command, and `reload` and `restart` requests are accepted
/// through a [RunController].
class RunCommand(
  final Directory workingDirectory, {
  ProcessStarter? startProcess,

  /// The input of the terminal, which is forwarded to `flutter run` so that
  /// its keys, such as `r` for hot reload, keep working.
  final Stream<List<int>>? input,

  /// Where the output of `flutter run` is mirrored to, the standard output
  /// and error of this process by default.
  final StringSink? out,
  final StringSink? err,
}) extends Command<int> implements TakesPositionalArguments {
  final ProcessStarter _startProcess = startProcess ?? Process.start;

  final _argParser = ArgParser.allowAnything();

  @override
  ArgParser get argParser => _argParser;

  @override
  String get name => 'run';

  @override
  String get category => CommandCategories.launching;

  @override
  String get description =>
      'Run the game with `flutter run` and remember where it is, so that the '
      'other commands find it. All the arguments except for --instance, which '
      'names the running instance, are passed on to `flutter run`.';

  @override
  String get invocation =>
      'flame run [--instance <name>] [flutter run arguments]';

  /// The introduction that is printed before the help of `flutter run` when
  /// `flame run --help` is called, since `flutter run` prints its own help.
  static const helpHeader =
      'Run the game with `flutter run` and remember where it is, so that the '
      'other flame commands find it without --uri.\n'
      '\n'
      'Usage: flame run [--instance <name>] [flutter run arguments]\n'
      '\n'
      '--instance gives this running instance a name, to choose it with the '
      '--instance option of the other commands when the project is started '
      'several times. It is named after its device by default.\n'
      '\n'
      'All the other arguments are passed on to `flutter run`, and its keys '
      'in the terminal, such as r for hot reload and q to quit, keep '
      'working. The Dart VM Service URI, the port for the reload, restart, '
      'stop and status commands and the log for the logs command are kept in '
      '.dart_tool/flame in the root of the project. Games started from '
      'different projects are separate, and when several are started from '
      'the same project the commands go to the one started last, unless '
      'another one is chosen with --instance, with --uri, or with --port for '
      'reload, restart, stop and status.\n'
      '\n'
      'When it runs in the background of an interactive shell, redirect its '
      'input from /dev/null, as `flutter run` needs that too.\n'
      '\n'
      'These are the options of `flutter run`:\n';

  @override
  Future<int> run() async {
    final (:instanceName, :arguments) = _parseInstanceName(argResults!.rest);
    if (arguments.contains('--help') || arguments.contains('-h')) {
      final outSink = out ?? stdout;
      final errSink = err ?? stderr;
      outSink.writeln(helpHeader);
      final process = await _startFlutterRun(['--help']);
      await forwardOutput(process, outSink, errSink);
      return await process.exitCode;
    }
    if (arguments.any((a) => a.startsWith('--vmservice-out-file'))) {
      throw UsageException(
        'flame run sets --vmservice-out-file itself, remove it from the '
        'arguments.',
        usage,
      );
    }

    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    RunInstance? created;
    final RunInstance instance;
    final Process process;
    try {
      instance = created = RunInstance.create(
        findProjectRoot(workingDirectory),
        server,
      );
      final name = instanceName ?? _deviceArgument(arguments);
      if (name != null) {
        await instance.claimName(
          name,
          isExact: instanceName != null,
          usage: usage,
        );
      }
      process = await _startFlutterRun([
        ...arguments,
        '--vmservice-out-file=${instance.vmServiceUriFile.path}',
      ]);
    } on Object {
      await server.close();
      created?.delete();
      rethrow;
    }

    // Ctrl+C is sent to `flutter run` as well, so it is ignored here to be
    // able to clean up after `flutter run` has stopped the game.
    final interrupts = ProcessSignal.sigint.watch().listen((_) {});
    final rawMode = _enableRawMode();
    try {
      return await RunController(
        process: process,
        instance: instance,
        server: server,
        input: input,
        out: out,
        err: err,
      ).run();
    } finally {
      rawMode?.restore();
      await interrupts.cancel();
    }
  }

  /// Takes the `--instance` option out of [arguments], since all the others are
  /// for `flutter run`.
  ({String? instanceName, List<String> arguments}) _parseInstanceName(
    List<String> arguments,
  ) {
    String? instanceName;
    final others = <String>[];
    for (var i = 0; i < arguments.length; i++) {
      final argument = arguments[i];
      if (argument == '--') {
        others.addAll(arguments.skip(i));
        break;
      } else if (argument == '--$instanceOption') {
        i++;
        instanceName = i < arguments.length ? arguments[i] : '';
      } else if (argument.startsWith('--$instanceOption=')) {
        instanceName = argument.substring('--$instanceOption='.length);
      } else {
        others.add(argument);
      }
    }
    instanceName = instanceName?.trim();
    if (instanceName != null &&
        (instanceName.isEmpty || instanceName.startsWith('-'))) {
      throw UsageException('--$instanceOption needs a name.', usage);
    }
    return (instanceName: instanceName, arguments: others);
  }

  /// The device that is passed to `flutter run`, if any.
  static String? _deviceArgument(List<String> arguments) {
    const longOption = '--device-id';
    for (final (i, argument) in arguments.indexed) {
      if (argument == '--') {
        break;
      }
      if (argument == '-d' || argument == longOption) {
        return arguments.elementAtOrNull(i + 1);
      }
      if (argument.startsWith('$longOption=')) {
        return argument.substring(longOption.length + 1);
      }
      if (argument.startsWith('-d')) {
        return argument.substring(2);
      }
    }
    return null;
  }

  Future<Process> _startFlutterRun(List<String> arguments) {
    return startFlutter(
      _startProcess,
      ['run', ...arguments],
      workingDirectory: workingDirectory,
    );
  }

  /// Puts the terminal in the same mode as `flutter run` does, so that single
  /// keys are forwarded right away instead of after a newline.
  _TerminalMode? _enableRawMode() {
    if (!identical(input, stdin) || !stdin.hasTerminal) {
      return null;
    }
    try {
      final mode = _TerminalMode(
        echoMode: stdin.echoMode,
        lineMode: stdin.lineMode,
      );
      stdin
        ..echoMode = false
        ..lineMode = false;
      return mode;
    } on StdinException {
      return null;
    }
  }
}

class _TerminalMode({
  required final bool echoMode,
  required final bool lineMode,
}) {
  void restore() {
    try {
      stdin
        ..echoMode = echoMode
        ..lineMode = lineMode;
    } on StdinException {
      // The terminal went away, there is nothing to restore.
    }
  }
}
