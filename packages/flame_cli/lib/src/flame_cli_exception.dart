import 'package:io/io.dart';

/// An error that stops a command, with a message that is meant to be shown to
/// the user and the [exitCode] that the process should exit with.
class const FlameCliException(
  final String message, {
  final ExitCode exitCode = ExitCode.software,
}) implements Exception {
  @override
  String toString() => message;
}

/// The error for an app that runs, but that has neither shown its widgets nor
/// created a game yet, so that connecting to it can succeed later.
class const AppNotReadyException() extends FlameCliException {
  this
    : super(
        'The app has not shown any widgets or created a game yet.',
        exitCode: ExitCode.unavailable,
      );
}
