import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_mcp/server.dart';
import 'package:flame_cli/src/commands/flame_command.dart';
import 'package:flame_cli/src/commands/run_command.dart';
import 'package:flame_cli/src/flame_command_runner.dart';
import 'package:flame_cli/src/mcp/flame_tools.dart';
import 'package:flame_cli/src/mcp/game_launcher.dart';
import 'package:path/path.dart' as p;

/// An MCP server that offers the commands of the CLI as tools, for the
/// project that [workingDirectory] is in.
///
/// Every call of one of the [commandTools] runs the command with a new
/// [FlameCommandRunner]. Images are returned inline. The games that were
/// started with the `run` tool are stopped when the server shuts down.
base class FlameMcpServer(
  super.channel,
  final Directory workingDirectory, {
  ProcessStarter? startProcess,
  final GameConnector? connect,
}) extends MCPServer with ToolsSupport {
  this
    : super.fromStreamChannel(
        implementation: Implementation(name: 'flame', version: '1.0.0'),
        instructions: _instructions,
      ) {
    registerTool(runTool, _run);
    for (final tool in commandTools) {
      registerTool(tool.toTool(), (request) => _runCommand(tool, request));
    }
  }

  static const _instructions =
      'Run, observe, change and play the Flame game of the current project. '
      'Start the game with run, look at it with snapshot and tree, play it '
      'with the input tools, and apply code changes with reload. The menus, '
      'forms and dialogs of the app are Flutter widgets, use them with the '
      'widgets and widget tools. For '
      'reproducible results, pause the game and advance it with step. '
      'Components are addressed by their id from tree, which changes when '
      'the game is restarted, or by the name of their ComponentKey if they '
      'have one, which does not change.';

  static const _defaultRunTimeout = 50;

  final _launcher = GameLauncher(
    workingDirectory,
    startProcess: startProcess,
    connect: connect,
  );

  /// The tool that starts the game, which unlike the others keeps running
  /// after the call.
  static final runTool = Tool(
    name: 'run',
    description:
        'Start the game of the project in debug mode and wait until it is '
        'reachable. It runs until it is stopped with the stop tool or the '
        'session ends.',
    inputSchema: ObjectSchema(
      properties: {
        'arguments': ListSchema(
          description:
              'The arguments for flutter run, for example ["-d", "macos"] to '
              'choose the device.',
          items: StringSchema(),
        ),
        'instance': StringSchema(
          description:
              'The name of this running instance, for the instance argument of '
              'the other tools when the project is started several times. The '
              'default is the device.',
        ),
        'timeout': NumberSchema(
          description:
              'The number of seconds to wait for the game, '
              '$_defaultRunTimeout by default. It keeps starting in the '
              'background afterwards.',
          minimum: 0,
        ),
      },
      additionalProperties: false,
    ),
    annotations: ToolAnnotations(
      readOnlyHint: false,
      destructiveHint: false,
      openWorldHint: false,
    ),
  );

  Future<CallToolResult> _run(CallToolRequest request) async {
    final arguments = request.arguments ?? const {};
    final timeout = arguments['timeout'] as num? ?? _defaultRunTimeout;
    final LaunchResult(:text, :isError) = await _launcher.launch(
      [
        if (arguments['instance'] case final instance?) '--instance=$instance',
        ...(arguments['arguments'] as List? ?? const []).cast<String>(),
      ],
      timeout: Duration(milliseconds: (timeout * 1000).round()),
    );
    return CallToolResult(
      content: [TextContent(text: text)],
      isError: isError,
    );
  }

  Future<CallToolResult> _runCommand(
    CommandTool tool,
    CallToolRequest request,
  ) async {
    final arguments = {...?request.arguments};
    final imagePathField = tool.imagePathField;
    final temporaryDirectory =
        imagePathField != null && !arguments.containsKey('output')
        ? await Directory.systemTemp.createTemp('flame_mcp')
        : null;
    try {
      if (temporaryDirectory != null) {
        arguments['output'] = p.join(temporaryDirectory.path, 'image.png');
      }

      final out = StringBuffer();
      final err = StringBuffer();
      final exitCode = await FlameCommandRunner(
        out: out,
        err: err,
        workingDirectory: workingDirectory,
        connect: connect,
      ).run(tool.toCommandLine(arguments));
      final isError = exitCode != 0 && !tool.resultExitCodes.contains(exitCode);
      if (!tool.json) {
        return CallToolResult(
          content: [TextContent(text: '$out$err'.trim())],
          isError: isError,
        );
      }

      final result = json.decode(out.toString());
      ImageContent? image;
      if (!isError && imagePathField != null && result is Map) {
        // An image of the differences shows nothing when there are none.
        if (result['identical'] != true) {
          final file = File(result[imagePathField] as String);
          image = ImageContent(
            data: base64Encode(await file.readAsBytes()),
            mimeType: 'image/png',
          );
        }
        if (temporaryDirectory != null) {
          result.remove(imagePathField);
        }
      }
      return CallToolResult(
        content: [
          ?image,
          TextContent(text: json.encode(result)),
        ],
        isError: isError,
      );
    } finally {
      await temporaryDirectory?.delete(recursive: true);
    }
  }

  @override
  Future<void> shutdown() async {
    await _launcher.dispose();
    await super.shutdown();
  }
}
