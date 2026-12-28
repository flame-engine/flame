import 'package:flame_cli/flame_cli.dart';
import 'package:test/test.dart';
import 'package:vm_service/vm_service.dart';

const _mainLibrary = 'package:my_game/main.dart';
const _serviceLibrary = 'package:flame/src/devtools/dev_tools_service.dart';

InstanceRef _instance(String kind, String? value, {bool isTruncated = false}) {
  return InstanceRef(
    kind: kind,
    id: 'objects/$kind',
    valueAsString: value,
    valueAsStringIsTruncated: isTruncated,
    classRef: ClassRef(id: 'classes/1', name: 'MyClass'),
  );
}

/// A Dart VM Service that answers the evaluated expressions with [results],
/// which are thrown when they are an [RPCError].
class _FakeService(final Map<String, Object> results) implements VmService {
  final evaluations = <(String, String, Map<String, String>?)>[];

  static LibraryRef _library(String uri) {
    return LibraryRef(id: uri, name: '', uri: uri);
  }

  final isolate = Isolate(
    id: 'isolates/1',
    rootLib: _library(_mainLibrary),
    libraries: [_library(_mainLibrary), _library(_serviceLibrary)],
  );

  @override
  Future<Isolate> getIsolate(String isolateId) async => isolate;

  @override
  Future<Response> evaluate(
    String isolateId,
    String targetId,
    String expression, {
    Map<String, String>? scope,
    bool? disableBreakpoints,
    String? idZoneId,
  }) async {
    evaluations.add((targetId, expression, scope));
    final result = results[expression]!;
    if (result is RPCError) {
      throw result;
    }
    return result as Response;
  }

  @override
  Future<Response> invoke(
    String isolateId,
    String targetId,
    String selector,
    List<String> argumentIds, {
    bool? disableBreakpoints,
    String? idZoneId,
  }) async {
    return _instance(InstanceKind.kString, '$selector of $targetId');
  }

  @override
  Future<Obj> getObject(
    String isolateId,
    String objectId, {
    int? offset,
    int? count,
    String? idZoneId,
  }) async {
    return Instance(
      id: objectId,
      kind: InstanceKind.kString,
      valueAsString: 'the whole text',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeService service;

  Future<ExpressionResult> evaluate(
    String expression,
    Object result, {
    Map<String, Object> others = const {},
    String? library,
    String? game,
  }) {
    service = _FakeService({expression: result, ...others});
    return FlameConnection.withService(
      'http://127.0.0.1:1/abc=/',
      service,
      'isolates/1',
      {},
    ).evaluate(expression, library: library, game: game);
  }

  test('converts the basic types to JSON', () async {
    final results = [
      (_instance(InstanceKind.kInt, '42'), ('int', 42)),
      (_instance(InstanceKind.kDouble, '4.0'), ('double', 4.0)),
      // How the web reports an integer.
      (_instance(InstanceKind.kDouble, '42'), ('int', 42)),
      (_instance(InstanceKind.kDouble, 'NaN'), ('double', 'NaN')),
      (_instance(InstanceKind.kBool, 'true'), ('bool', true)),
      (_instance(InstanceKind.kNull, 'null'), ('Null', null)),
      (_instance(InstanceKind.kString, 'text'), ('String', 'text')),
      (
        _instance(InstanceKind.kString, 'the', isTruncated: true),
        (
          'String',
          'the whole text',
        ),
      ),
      (
        _instance(InstanceKind.kList, null),
        (
          'List',
          'toString of objects/List',
        ),
      ),
      (
        _instance(InstanceKind.kPlainInstance, null),
        (
          'MyClass',
          'toString of objects/PlainInstance',
        ),
      ),
    ];
    for (final (result, (type, value)) in results) {
      final actual = await evaluate('x', result);
      expect((actual.type, actual.value), (type, value));
    }
    expect(service.evaluations.single, (_mainLibrary, 'x', null));
  });

  test('evaluates in another library', () async {
    final result = _instance(InstanceKind.kInt, '1');
    await evaluate('x', result, library: _serviceLibrary);
    expect(service.evaluations.single.$1, _serviceLibrary);

    await expectLater(
      evaluate('x', result, library: 'package:other/other.dart'),
      throwsA(
        isA<FlameCliException>().having(
          (e) => e.exitCode,
          'exitCode',
          ExitCode.data,
        ),
      ),
    );
  });

  test('gives access to the selected game', () async {
    await evaluate(
      'game.score',
      _instance(InstanceKind.kInt, '1'),
      others: {
        "DevToolsService.instance.findGame('MyGame').game": _instance(
          InstanceKind.kPlainInstance,
          null,
        ),
      },
      game: 'MyGame',
    );
    final (library, expression, scope) = service.evaluations.last;
    expect((library, expression), (_mainLibrary, 'game.score'));
    expect(scope, {'game': 'objects/PlainInstance'});
  });

  test('escapes the type of the selected game', () async {
    await evaluate(
      'game',
      _instance(InstanceKind.kInt, '1'),
      others: {
        r"DevToolsService.instance.findGame('My\$Game\'\\').game": _instance(
          InstanceKind.kPlainInstance,
          null,
        ),
      },
      game: r"My$Game'\",
    );
    expect(service.evaluations.last.$3, {'game': 'objects/PlainInstance'});
  });

  group('fails', () {
    Matcher failure(ExitCode exitCode, String message) {
      return throwsA(
        isA<FlameCliException>()
            .having((e) => e.exitCode, 'exitCode', exitCode)
            .having((e) => e.message, 'message', contains(message)),
      );
    }

    test('when the expression does not compile', () async {
      await expectLater(
        evaluate(
          'nope',
          RPCError('evaluate', 113, 'Expression compilation error', {
            'details': "Undefined name 'nope'.",
          }),
        ),
        failure(ExitCode.data, "Undefined name 'nope'."),
      );
      // How the web reports it.
      await expectLater(
        evaluate(
          'nope',
          ErrorRef(
            id: 'errors/1',
            kind: ErrorKind.kUnhandledException,
            message: "CompilationError: Undefined name 'nope'.",
          ),
        ),
        failure(ExitCode.data, "evaluated: Undefined name 'nope'."),
      );
    });

    test('when there is no game yet', () async {
      await expectLater(
        evaluate(
          'game',
          RPCError('evaluate', 113, "Undefined name 'game'."),
          others: {
            'DevToolsService.instance.findGame(null).game': _instance(
              InstanceKind.kNull,
              'null',
            ),
          },
        ),
        failure(ExitCode.data, 'has not created a game yet'),
      );
    });

    test('when the expression throws', () async {
      await expectLater(
        evaluate(
          'x',
          ErrorRef(
            id: 'errors/1',
            kind: ErrorKind.kUnhandledException,
            message: 'Bad state: x',
          ),
        ),
        failure(ExitCode.software, 'threw an error: Bad state: x'),
      );
    });
  });

  group('registerFlameExtensions', () {
    const expression = 'DevToolsService.instance.ensureExtensions()';

    Future<bool> register(Object result) {
      service = _FakeService({expression: result});
      return registerFlameExtensions(service, service.isolate);
    }

    test('tells whether the app shows its widgets', () async {
      expect(await register(_instance(InstanceKind.kBool, 'true')), isTrue);
      expect(service.evaluations.single.$1, _serviceLibrary);
      expect(await register(_instance(InstanceKind.kBool, 'false')), isFalse);
    });

    test('fails with an older version of Flame, or without it', () async {
      expect(await register(RPCError('evaluate', 113, 'No method')), isFalse);
      expect(
        await registerFlameExtensions(service, Isolate(id: 'isolates/1')),
        isFalse,
      );
    });
  });
}
