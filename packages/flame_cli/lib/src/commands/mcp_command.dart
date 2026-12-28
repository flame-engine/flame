import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dart_mcp/stdio.dart';
import 'package:flame_cli/src/command_categories.dart';
import 'package:flame_cli/src/commands/flame_command.dart';
import 'package:flame_cli/src/commands/run_command.dart';
import 'package:flame_cli/src/mcp/flame_mcp_server.dart';
import 'package:flame_cli/src/positional_arguments.dart';
import 'package:io/io.dart';
import 'package:path/path.dart' as p;

/// Runs a [FlameMcpServer] on the standard input and output, until the client
/// closes the input or the process is asked to stop.
class McpCommand(
  final StringSink out,
  final Directory workingDirectory, {
  final ProcessStarter? startProcess,
  final GameConnector? connect,

  /// Where the messages of the client are read from, the standard input of
  /// this process by default.
  final Stream<List<int>>? input,
}) extends Command<int> implements SuggestsArguments {
  this {
    argParser.addOption(
      'directory',
      abbr: 'd',
      help:
          'The directory of the project, for clients that do not start the '
          'server in it.',
    );
  }

  @override
  String get name => 'mcp';

  @override
  String get category => CommandCategories.serving;

  @override
  String get description =>
      'Run an MCP server that offers the other commands as tools to AI '
      'coding agents, on the standard input and output.';

  @override
  String? suggestionFor(String argument) => '--directory $argument';

  @override
  Future<int> run() async {
    final directory = Directory(
      p.normalize(
        p.join(
          workingDirectory.absolute.path,
          argResults!.option('directory') ?? '.',
        ),
      ),
    );
    if (!directory.existsSync()) {
      throw UsageException('${directory.path} does not exist.', usage);
    }

    final output = StreamController<List<int>>();
    final written = utf8.decoder.bind(output.stream).forEach(out.write);
    final server = FlameMcpServer(
      stdioChannel(input: input ?? stdin, output: output),
      directory,
      startProcess: startProcess,
      connect: connect,
    );
    // The games that the server started have to be stopped before it exits,
    // which it has to do explicitly, as the client still holds its standard
    // input open.
    Future<void> stop(ProcessSignal _) async {
      await server.shutdown();
      exit(ExitCode.success.code);
    }

    final signals = [
      ProcessSignal.sigint,
      if (!Platform.isWindows) ProcessSignal.sigterm,
    ].map((s) => s.watch().listen(stop)).toList();
    try {
      await server.done;
      await written;
    } finally {
      await output.close();
      for (final signal in signals) {
        await signal.cancel();
      }
    }
    return ExitCode.success.code;
  }
}
