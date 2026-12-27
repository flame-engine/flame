import 'package:args/command_runner.dart';

/// A command that takes positional arguments, which it reads and validates
/// itself.
///
/// The runner fails with a usage error when any other command is called with
/// positional arguments, so that they are never silently ignored.
abstract interface class TakesPositionalArguments() implements Command<int>;

/// A command that knows what was probably meant when it is called with a
/// positional argument that it doesn't take.
abstract interface class SuggestsArguments() implements Command<int> {
  /// The arguments that were probably meant instead of [argument], for example
  /// `--frames 3`, or null if there is nothing to suggest.
  String? suggestionFor(String argument);
}
