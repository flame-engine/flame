import 'package:flame_cli/src/command_categories.dart';
import 'package:flame_cli/src/commands/flame_command.dart';
import 'package:flame_cli/src/commands/input_commands.dart'
    show formatCoordinate;
import 'package:flame_cli/src/flame_connection.dart';
import 'package:flame_cli/src/game_responses.dart';
import 'package:flame_cli/src/json_output.dart';
import 'package:io/io.dart';

/// Lists the games of the app, which can be selected with the `--game` option
/// of the other commands.
class GamesCommand(super.out, super.workingDirectory) extends FlameCommand {
  this : super(hasGameOption: false);

  @override
  String get name => 'games';

  @override
  String get category => CommandCategories.observing;

  @override
  String get description =>
      'List the games of the app, for the --game option of the other '
      'commands.';

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    final games = await connection.getGames();
    if (jsonOutput) {
      out.writeln(
        toJsonOutput({
          'games': [for (final game in games) game.toJson()],
        }),
      );
    } else if (games.isEmpty) {
      out.writeln('No games have been created yet.');
    } else {
      for (final game in games) {
        out.writeln(formatGame(game));
      }
    }
    return ExitCode.success.code;
  }
}

/// Formats a game as one line, for example
/// `MyGame (id: 1) size 800,600, attached, current`.
String formatGame(GameInfo game) {
  final details = [
    if (game.size case final size?)
      'size ${formatCoordinate(size.x)},${formatCoordinate(size.y)}'
    else
      'no size',
    if (game.isAttached) 'attached' else 'not attached',
    if (game.isCurrent) 'current',
  ];
  return '$game ${details.join(', ')}';
}
