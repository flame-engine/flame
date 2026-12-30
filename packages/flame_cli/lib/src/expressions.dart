import 'package:flame_cli/src/flame_cli_exception.dart';
import 'package:flame_cli/src/flame_connection.dart';
import 'package:io/io.dart';
import 'package:vm_service/vm_service.dart' hide Error;

const _serviceLibrary = 'package:flame/src/devtools/dev_tools_service.dart';

/// Registers the service extensions of Flame in the app that runs in
/// [isolate], which otherwise only happens when a game is created.
///
/// Returns false when the app has neither shown its widgets nor created a game
/// yet, and null when that is unknown, because the app doesn't use a recent
/// version of Flame or can't evaluate expressions.
Future<bool?> registerFlameExtensions(
  VmService service,
  Isolate isolate,
) async {
  final library = _findLibrary(isolate, _serviceLibrary);
  if (library == null) {
    return null;
  }
  try {
    final result = await service.evaluate(
      isolate.id!,
      library.id!,
      'DevToolsService.instance.ensureExtensions()',
      disableBreakpoints: true,
    );
    return result is InstanceRef ? result.valueAsString == 'true' : null;
  } on RPCError {
    return null;
  } on SentinelException {
    return null;
  }
}

/// The result of an expression that was evaluated in the app.
class const ExpressionResult({
  required final String type,

  /// The value of a number, a boolean, a string or null, and what `toString`
  /// returns for other objects.
  required final Object? value,
}) {
  Map<String, Object?> toJson() => {'type': type, 'value': value};
}

/// Evaluates expressions in the running app through the Dart VM Service.
extension FlameExpressions on FlameConnection {
  /// Evaluates [expression] in the library with the URI [library], or in the
  /// one with the `main` function of the app.
  ///
  /// If the expression mentions `game`, that is the current game, or the one
  /// with the id or type [game].
  ///
  /// Throws a [FlameCliException] when the expression doesn't compile, with
  /// [ExitCode.data], or when it throws.
  Future<ExpressionResult> evaluate(
    String expression, {
    String? library,
    String? game,
  }) async {
    var hint = '';
    try {
      final isolate = await service.getIsolate(isolateId);
      final target = library == null
          ? isolate.rootLib
          : _findLibrary(isolate, library);
      if (target == null) {
        throw FlameCliException(
          'The app has no library with the URI $library.',
          exitCode: ExitCode.data,
        );
      }
      final usesGame = RegExp(r'\bgame\b').hasMatch(expression);
      final gameId = usesGame ? await _findGame(isolate, game) : null;
      if (usesGame && gameId == null) {
        hint = '\nThe app has not created a game yet.';
      }
      final result = await service.evaluate(
        isolateId,
        target.id!,
        expression,
        scope: gameId == null ? null : {'game': gameId},
        // Nothing would resume the app, so the command would never finish.
        disableBreakpoints: true,
      );
      if (result is! InstanceRef) {
        throw _failure(result, hint: hint);
      }
      return ExpressionResult(
        type: _typeOf(result),
        value: await _valueOf(result),
      );
    } on RPCError catch (error, stackTrace) {
      Error.throwWithStackTrace(
        FlameCliException(
          'The expression could not be evaluated: '
          '${(error.details ?? error.message).trim()}$hint',
          exitCode: ExitCode.data,
        ),
        stackTrace,
      );
    } on SentinelException catch (error, stackTrace) {
      Error.throwWithStackTrace(
        FlameCliException(
          'The app is no longer running: ${error.sentinel.valueAsString}',
          exitCode: ExitCode.unavailable,
        ),
        stackTrace,
      );
    }
  }

  Future<String?> _findGame(Isolate isolate, String? game) async {
    final library = _findLibrary(isolate, _serviceLibrary);
    if (library == null) {
      return null;
    }
    final selector = game == null
        ? 'null'
        : "'${game.replaceAllMapped(RegExp(r"[\\$']"), (m) => '\\${m[0]}')}'";
    final result = await service.evaluate(
      isolateId,
      library.id!,
      'DevToolsService.instance.findGame($selector).game',
      disableBreakpoints: true,
    );
    return result is InstanceRef && result.kind != InstanceKind.kNull
        ? result.id
        : null;
  }

  /// The type of [result], where the private implementations of the basic types
  /// are named after what they implement.
  String _typeOf(InstanceRef result) {
    return switch (result.kind) {
      InstanceKind.kNull => 'Null',
      InstanceKind.kBool => 'bool',
      InstanceKind.kString => 'String',
      InstanceKind.kInt => 'int',
      // All the numbers are doubles on the web.
      InstanceKind.kDouble =>
        int.tryParse(result.valueAsString!) == null ? 'double' : 'int',
      InstanceKind.kList => 'List',
      InstanceKind.kMap => 'Map',
      InstanceKind.kSet => 'Set',
      final kind => result.classRef?.name ?? kind ?? 'Object',
    };
  }

  Future<Object?> _valueOf(InstanceRef result) async {
    final text = result.valueAsString;
    switch (result.kind) {
      case InstanceKind.kNull:
        return null;
      case InstanceKind.kBool:
        return text == 'true';
      case InstanceKind.kInt || InstanceKind.kDouble:
        // JSON has no representation of infinity and NaN.
        final value = num.tryParse(text!);
        return value != null && value.isFinite ? value : text;
      case InstanceKind.kString:
        return await _stringOf(result);
    }
    final string = await service.invoke(
      isolateId,
      result.id!,
      'toString',
      const [],
      disableBreakpoints: true,
    );
    if (string is! InstanceRef) {
      throw _failure(string);
    }
    return await _stringOf(string);
  }

  /// The whole text of [string], since a reference only has the start of it.
  Future<String> _stringOf(InstanceRef string) async {
    if (string.valueAsStringIsTruncated ?? false) {
      final object = await service.getObject(isolateId, string.id!);
      if (object is Instance) {
        return object.valueAsString ?? '';
      }
    }
    return string.valueAsString ?? '';
  }

  static FlameCliException _failure(Response response, {String hint = ''}) {
    if (response is! ErrorRef) {
      return FlameCliException(
        'The expression could not be evaluated: $response',
      );
    }
    final message = response.message?.trim() ?? '';
    // On the web the errors of the compiler are reported like this.
    const compilationError = 'CompilationError:';
    return message.startsWith(compilationError)
        ? FlameCliException(
            'The expression could not be evaluated: '
            '${message.substring(compilationError.length).trim()}$hint',
            exitCode: ExitCode.data,
          )
        : FlameCliException('The expression threw an error: $message');
  }
}

LibraryRef? _findLibrary(Isolate isolate, String uri) {
  return isolate.libraries?.where((library) => library.uri == uri).firstOrNull;
}
