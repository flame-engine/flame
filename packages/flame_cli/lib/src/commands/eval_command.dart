import 'package:args/command_runner.dart';
import 'package:flame_cli/src/command_categories.dart';
import 'package:flame_cli/src/commands/flame_command.dart';
import 'package:flame_cli/src/expressions.dart';
import 'package:flame_cli/src/flame_connection.dart';
import 'package:flame_cli/src/positional_arguments.dart';
import 'package:io/io.dart';

/// Evaluates a Dart expression in the running app and prints the result.
class EvalCommand(super.out, super.workingDirectory)
    extends FlameCommand
    implements TakesPositionalArguments {
  this {
    argParser.addOption(
      'library',
      abbr: 'l',
      help:
          'The URI of the library whose names the expression can use, for '
          'example package:my_game/player.dart. By default that is the one '
          'with the main function of the app.',
    );
  }

  @override
  String get name => 'eval';

  @override
  String get category => CommandCategories.observing;

  @override
  String get description =>
      'Evaluate a Dart expression in the running app and print the result. '
      'The current game is available as `game`.';

  @override
  String get invocation => 'flame eval <expression> [arguments]';

  late String _expression;

  @override
  void validate() {
    final rest = argResults!.rest;
    if (rest.length != 1 || rest.single.trim().isEmpty) {
      throw UsageException(
        'Pass one expression, in quotes if it has spaces.',
        usage,
      );
    }
    _expression = rest.single;
  }

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    final result = await connection.evaluate(
      _expression,
      library: argResults!.option('library'),
      game: argResults!.option('game'),
    );
    writeResult(result.toJson(), '${result.value}');
    return ExitCode.success.code;
  }
}
