import 'dart:async';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:flame_cli/src/command_categories.dart';
import 'package:flame_cli/src/commands/control_commands.dart';
import 'package:flame_cli/src/commands/flame_command.dart';
import 'package:flame_cli/src/flame_cli_exception.dart';
import 'package:flame_cli/src/flame_connection.dart';
import 'package:flame_cli/src/json_output.dart';
import 'package:flame_cli/src/run_controller.dart';
import 'package:flame_cli/src/run_instance.dart';
import 'package:io/io.dart';

/// Reports whether a game that was started with `flame run` is running for
/// the project, and whether it can be reached through the Dart VM Service.
///
/// When none is chosen, all the running instances of the project are listed
/// too.
///
/// It exits with success only when the game is running and reachable, so
/// that scripts can wait for the game to start or check that it is still
/// there.
class StatusCommand(
  @override final StringSink out,
  final Directory workingDirectory, {
  GameConnector? connect,
}) extends Command<int> with JsonOutput {
  this {
    argParser.addOption(
      'uri',
      abbr: 'u',
      help:
          'The Dart VM Service URI of a game that was not started with '
          '`flame run`, to check whether it is reachable.',
    );
    addPortOption(argParser);
    addInstanceOption(argParser);
    addJsonFlag(argParser);
  }

  final GameConnector _connect = connect ?? FlameConnection.connect;

  @override
  String get name => 'status';

  @override
  String get category => CommandCategories.launching;

  @override
  String get description =>
      'Show whether the game that was started with `flame run` is running '
      'and reachable, together with its Dart VM Service URI and control '
      'port, and list all the running instances of the project. Exits with 0 '
      'only when the game is running and reachable.';

  @override
  Future<int> run() async {
    final uriOption = argResults!.option('uri');
    final port = parsePortOption(argResults!, usage);
    if (uriOption != null && port != null) {
      throw UsageException('--uri cannot be combined with --port.', usage);
    }

    final instanceName = parseInstanceOption(argResults!, usage);

    // The other instances are only listed when none is chosen.
    List<GameStatus>? instances;
    final GameStatus status;
    if (uriOption != null) {
      final reached = await _withGameStatus(
        GameStatus(running: true, vmServiceUri: uriOption),
      );
      status = reached.copyWith(running: reached.reachable ?? false);
    } else if (instanceName != null) {
      status = await _instanceStatus(instanceName);
    } else if (port != null) {
      status = await _portStatus(port);
    } else {
      final currentPort = findControlPort(workingDirectory);
      final running = await findRunningInstances(workingDirectory);
      instances = await Future.wait(
        running.map((status) => _withGameStatus(_fromRunStatus(status))),
      );
      status =
          instances.where((i) => i.controlPort == currentPort).firstOrNull ??
          await _portStatus(currentPort);
      if (status.running && !instances.contains(status)) {
        // It was started by a version of `flame run` without instances.
        instances.add(status);
      }
    }

    if (jsonOutput) {
      out.writeln(
        toJsonOutput({
          ...status.toJson(),
          if (instances != null)
            'instances': [
              for (final instance in instances)
                {
                  ...instance.toJson(),
                  'current': instance.controlPort == status.controlPort,
                },
            ],
        }),
      );
    } else {
      _printStatus(status);
      if (instances != null &&
          (instances.length > 1 || (instances.isNotEmpty && !status.running))) {
        out.writeln('Instances:');
        for (final instance in instances) {
          final isCurrent = instance.controlPort == status.controlPort;
          out.writeln('  ${_formatInstance(instance, isCurrent: isCurrent)}');
        }
      }
    }
    final ok = status.running && status.reachable == true;
    return (ok ? ExitCode.success : ExitCode.unavailable).code;
  }

  Future<GameStatus> _instanceStatus(String name) async {
    try {
      final status = await findRunningInstance(workingDirectory, name);
      return await _withGameStatus(_fromRunStatus(status));
    } on FlameCliException catch (error) {
      return GameStatus(running: false, error: error.message);
    }
  }

  Future<GameStatus> _portStatus(int? port) async {
    if (port == null) {
      return const GameStatus(
        running: false,
        error:
            'No game that was started with `flame run` was found for this '
            'project.',
      );
    }
    final RunResponse response;
    try {
      response = await sendRunRequest(
        workingDirectory,
        RunRequest.status,
        port: port,
      );
    } on FlameCliException catch (error) {
      return GameStatus(
        running: false,
        controlPort: port,
        error: error.message,
      );
    }
    final status = response.status;
    return status == null
        ? GameStatus(running: true, controlPort: port, reachable: false)
        : await _withGameStatus(_fromRunStatus(status));
  }

  static GameStatus _fromRunStatus(RunStatus status) {
    final uri = status.vmServiceUri;
    return GameStatus(
      running: true,
      name: status.name,
      device: status.device,
      projectDirectory: status.projectDirectory,
      controlPort: status.controlPort,
      processId: status.processId,
      vmServiceUri: uri,
      reachable: uri == null ? false : null,
      error: uri == null
          ? 'The game is still starting, it has not reported its Dart VM '
                'Service URI yet.'
          : null,
    );
  }

  /// How long to wait for a game, so that one that hangs doesn't keep the
  /// status of the others from being shown.
  static const _timeout = Duration(seconds: 5);

  /// Adds whether the game with the URI of [status] can be reached, if it has
  /// one.
  Future<GameStatus> _withGameStatus(GameStatus status) async {
    final uri = status.vmServiceUri;
    if (uri == null) {
      return status;
    }
    const noAnswer = 'The game did not answer within 5 seconds.';
    final FlameConnection connection;
    final connecting = _connect(uri);
    try {
      connection = await connecting.timeout(_timeout);
    } on TimeoutException {
      connecting.then((connection) => connection.dispose()).ignore();
      return status.copyWith(reachable: false, error: noAnswer);
    } on FlameCliException catch (error) {
      return status.copyWith(reachable: false, error: error.message);
    }
    try {
      return status.copyWith(
        reachable: true,
        paused: await connection.getPaused().timeout(_timeout),
      );
    } on TimeoutException {
      // This happens on devices that suspend apps in the background.
      return status.copyWith(
        reachable: false,
        error: noAnswer,
      );
    } on FlameCliException {
      return status.copyWith(reachable: true);
    } finally {
      await connection.dispose();
    }
  }

  void _printStatus(GameStatus status) {
    const yesOrNo = {true: 'yes', false: 'no'};

    out.writeln('Running: ${yesOrNo[status.running]}');
    final fields = {
      'Name': status.name,
      'Device': status.device,
      'Project': status.projectDirectory,
      'Control port': status.controlPort,
      'Process id of flutter run': status.processId,
      'Dart VM Service URI': status.vmServiceUri,
    };
    for (final MapEntry(:key, :value) in fields.entries) {
      if (value != null) {
        out.writeln('$key: $value');
      }
    }
    if (status.reachable case final reachable?) {
      out.writeln('Reachable: ${yesOrNo[reachable]}');
    }
    if (status.paused case final paused?) {
      out.writeln('Paused: ${yesOrNo[paused]}');
    }
    if (status.error case final error?) {
      out.writeln(error);
    }
  }
}

/// Formats an instance as one line, for example
/// `linux (Linux) port 50312, reachable, current`.
String _formatInstance(GameStatus instance, {required bool isCurrent}) {
  final GameStatus(:name, :device) = instance;
  final title = '${name ?? 'unnamed'}${device == null ? '' : ' ($device)'}';
  return [
    '$title port ${instance.controlPort}',
    if (instance.vmServiceUri == null)
      'starting'
    else if (instance.reachable == true)
      'reachable'
    else
      'not reachable',
    if (instance.paused ?? false) 'paused',
    if (isCurrent) 'current',
  ].join(', ');
}

/// What `flame status` reports about a game, where the fields that are not
/// known are null.
class const GameStatus({
  /// Whether `flame run` answered, or with `--uri` whether the game could be
  /// reached.
  required final bool running,
  final String? name,
  final String? device,
  final String? projectDirectory,
  final int? controlPort,
  final int? processId,
  final String? vmServiceUri,

  /// Whether the Flame game could be reached through [vmServiceUri].
  final bool? reachable,
  final bool? paused,

  /// Why the game is not running or not reachable.
  final String? error,
}) {
  /// A copy of this status where the given fields are replaced.
  GameStatus copyWith({
    bool? running,
    bool? reachable,
    bool? paused,
    String? error,
  }) {
    return GameStatus(
      running: running ?? this.running,
      name: name,
      device: device,
      projectDirectory: projectDirectory,
      controlPort: controlPort,
      processId: processId,
      vmServiceUri: vmServiceUri,
      reachable: reachable ?? this.reachable,
      paused: paused ?? this.paused,
      error: error ?? this.error,
    );
  }

  Map<String, Object> toJson() {
    return {
      'running': running,
      'name': ?name,
      'device': ?device,
      'projectDirectory': ?projectDirectory,
      'controlPort': ?controlPort,
      'processId': ?processId,
      'vmServiceUri': ?vmServiceUri,
      'reachable': ?reachable,
      'paused': ?paused,
      'error': ?error,
    };
  }
}
