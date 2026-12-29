import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:flame_cli/src/flame_cli_exception.dart';
import 'package:flame_cli/src/flame_command_runner.dart';
import 'package:flame_cli/src/flame_connection.dart';
import 'package:flame_cli/src/json_output.dart';
import 'package:flame_cli/src/run_instance.dart';
import 'package:flame_cli/src/selected_game_connection.dart';
import 'package:flame_cli/src/vm_service_uri_file.dart';
import 'package:io/io.dart';

/// Connects to the game at the given URI, as [FlameConnection.connect] does.
typedef GameConnector = Future<FlameConnection> Function(String uri);

/// A command that talks to a running game.
///
/// The game is found through the `--uri` option, or if that isn't given,
/// through the file that `flame run` writes the URI of the game to, or that of
/// the instance that is chosen with `--instance`. When the
/// app has several games, `--game` selects one of them. Every such command has
/// the `--json` flag, and prints its result with [writeResult].
abstract class FlameCommand(
  @override final StringSink out,
  final Directory workingDirectory, {
  GameConnector? connect,
  bool hasGameOption = true,
}) extends Command<int> with JsonOutput {
  this {
    argParser.addOption(
      'uri',
      abbr: 'u',
      help:
          'The Dart VM Service URI of the running game, as printed by '
          '`flutter run`. Not needed if the game was started with '
          '`flame run`.',
    );
    addInstanceOption(argParser);
    if (hasGameOption) {
      addGameOption(argParser);
    }
    addJsonFlag(argParser);
  }

  final GameConnector? _connect = connect;
  final bool _hasGameOption = hasGameOption;

  /// Whether the command can also start before the app has created a game, in
  /// which case the `--game` option is not checked until there is one.
  bool get canStartWithoutGame => false;

  /// Validates the options, before a connection to the game is made.
  void validate() {}

  /// Runs the command with a [connection] to the game.
  Future<int> runWithConnection(FlameConnection connection);

  @override
  Future<int> run() async {
    validate();
    final connection = await connect();
    try {
      return await runWithConnection(connection);
    } finally {
      await connection.dispose();
    }
  }

  /// Connects to the game that the options select.
  Future<FlameConnection> connect() async {
    final instance = parseInstanceOption(argResults!, usage);
    final runner = this.runner;
    return await connectToGame(
      workingDirectory,
      uriOption: argResults!.option('uri'),
      instance: instance,
      game: _hasGameOption ? argResults!.option('game') : null,
      allowNoGame: canStartWithoutGame,
      connect:
          _connect ??
          (runner is FlameCommandRunner
              ? runner.connect
              : FlameConnection.connect),
    );
  }
}

/// Whether [error] is what the app answers to a request about a game when it
/// hasn't created one yet.
bool isNoGameError(Object error) {
  return error is FlameCliException &&
      error.exitCode == ExitCode.data &&
      error.message.contains('No FlameGame has been created');
}

/// Adds the `--game` option, which selects one of the games of the app.
void addGameOption(ArgParser argParser, {String prefix = ''}) {
  argParser.addOption(
    'game',
    abbr: 'g',
    help:
        '${prefix}The id or the type of the game that the command is for, as '
        'listed by the games command. Only needed when the app has several '
        'games and the command is not for the current one.',
  );
}

/// Connects to the running game, which is [uriOption] when it is given, and
/// otherwise the game that `flame run` started for the project that
/// [workingDirectory] is in. When several instances of it are running this is
/// the one with the name [instance], or the last started one without it.
///
/// With [game], the id or the type of one of the games of the app, the calls
/// of the connection go to that game instead of the current one. It has to
/// exist already, unless [allowNoGame] is true and the app has no games yet.
///
/// Throws a [FlameCliException] when no running game is found or when it
/// cannot be reached, which says where the URI came from when it was read
/// from the file that `flame run` writes.
Future<FlameConnection> connectToGame(
  Directory workingDirectory, {
  String? uriOption,
  String? instance,
  String? game,
  bool allowNoGame = false,
  GameConnector connect = FlameConnection.connect,
}) async {
  final connection = await _connectToApp(
    workingDirectory,
    instance == null
        ? uriOption
        : await findInstanceVmServiceUri(workingDirectory, instance),
    connect,
  );
  if (game == null) {
    return connection;
  }
  final selected = SelectedGameConnection(connection, game);
  try {
    // Fails if there is no such game, or if the version of Flame is too old to
    // select a game, which would otherwise ignore it.
    await selected.getGames();
  } on Object catch (error) {
    if (!allowNoGame || !isNoGameError(error)) {
      await connection.dispose();
      rethrow;
    }
  }
  return selected;
}

Future<FlameConnection> _connectToApp(
  Directory workingDirectory,
  String? uriOption,
  GameConnector connect,
) async {
  final (:uri, :file) = findVmServiceUri(
    workingDirectory,
    uriOption: uriOption,
  );
  if (file == null) {
    return await connect(uri);
  }

  try {
    return await connect(uri);
  } on AppNotReadyException {
    // The app answered, so it hasn't been stopped.
    rethrow;
  } on FlameCliException catch (error, stackTrace) {
    Error.throwWithStackTrace(
      FlameCliException(
        '${error.message}\nThe URI was read from ${file.path}, the game '
        'might have been stopped.',
        exitCode: error.exitCode,
      ),
      stackTrace,
    );
  }
}
