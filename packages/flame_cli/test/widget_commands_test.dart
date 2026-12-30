import 'dart:convert';

import 'package:flame_cli/flame_cli.dart';
import 'package:test/test.dart';
import 'package:vm_service/vm_service.dart' show VmService;

const _uri = 'http://127.0.0.1:1/abc=/';

const _button = {
  'id': 1,
  'kind': 'button',
  'type': 'FilledButton',
  'key': 'login',
  'text': 'Log in',
  'position': [10.0, 20.5],
  'size': [100.0, 48.0],
  'enabled': false,
  'visible': true,
  'hittable': true,
};

const _field = {
  'id': 2,
  'kind': 'field',
  'type': 'TextField',
  'label': 'Email',
  'value': 'a@b.c',
  'enabled': true,
  'focused': true,
  'visible': true,
  'hittable': false,
};

/// A connection that answers every call with [response] and records the
/// calls.
class _FakeConnection(final Map<String, dynamic> response)
    implements FlameConnection {
  final calls = <(String, Map<String, String>?)>[];

  @override
  bool supports(String method) => true;

  @override
  VmService get service => throw UnimplementedError();

  @override
  String get isolateId => throw UnimplementedError();

  @override
  String get uri => _uri;

  @override
  Future<Map<String, dynamic>> call(
    String method, {
    Map<String, String>? args,
  }) async {
    calls.add((method, args));
    return response;
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  late StringBuffer out;
  late StringBuffer err;
  late _FakeConnection connection;

  setUp(() {
    out = StringBuffer();
    err = StringBuffer();
  });

  Future<int> run(
    List<String> arguments, [
    Map<String, dynamic> response = const {},
  ]) {
    connection = _FakeConnection(response);
    return FlameCommandRunner(
      out: out,
      err: err,
      connect: (_) async => connection,
    ).run([...arguments, '--uri', _uri]);
  }

  group('widgets', () {
    test('lists the widgets as text', () async {
      final exitCode = await run(
        ['widgets', '--text', 'in', '--off-screen'],
        {
          'widgets': [_button, _field],
        },
      );

      expect(exitCode, 0);
      expect(connection.calls.single.$1, 'getWidgets');
      expect(connection.calls.single.$2, {'text': 'in', 'offScreen': 'true'});
      expect(
        out.toString(),
        'FilledButton "Log in" (id: 1) key login, position 10,20.5, '
        'size 100,48, disabled\n'
        'TextField "Email" (id: 2) value "a@b.c", focused, covered\n',
      );
    });

    test('lists the widgets as JSON', () async {
      const response = {
        'widgets': [_button, _field],
      };
      expect(await run(['widgets', '--json'], response), 0);
      expect(json.decode(out.toString()), response);
    });

    test('tells which fields are read-only', () async {
      const field = {..._field, 'readOnly': true};
      const response = {
        'widgets': [field],
      };
      await run(['widgets'], response);
      expect(out.toString(), contains('focused, read-only, covered'));
      out.clear();
      await run(['widgets', '--json'], response);
      expect(json.decode(out.toString()), response);
    });

    test('says when nothing was found', () async {
      expect(await run(['widgets'], {'widgets': <Object>[]}), 0);
      expect(out.toString(), 'No widgets were found.\n');
    });
  });

  group('widget tap', () {
    test('taps a widget', () async {
      final exitCode = await run(
        ['widget', 'tap', '--type', 'FilledButton', '--index', '1', '--exact'],
        {
          'position': [60, 44.5],
          'widget': _button,
        },
      );

      expect(exitCode, 0);
      expect(connection.calls.single.$1, 'tapWidget');
      expect(connection.calls.single.$2, {
        'type': 'FilledButton',
        'exact': 'true',
        'index': '1',
      });
      expect(
        out.toString(),
        'Tapped FilledButton "Log in" (id: 1) at 60,44.5.\n',
      );
    });

    test('taps a position', () async {
      expect(await run(['widget', 'tap', '10,20', '--json']), 0);
      expect(connection.calls.single.$2, {'x': '10.0', 'y': '20.0'});
      expect(json.decode(out.toString()), {
        'position': {'x': 10.0, 'y': 20.0},
      });
    });

    test('needs either a position or a widget', () async {
      for (final arguments in [
        <String>[],
        ['1,2', '--text', 'Play'],
        ['abc'],
        ['--id', 'abc'],
        ['--index', '-1'],
      ]) {
        expect(
          await run(['widget', 'tap', ...arguments]),
          ExitCode.usage.code,
          reason: '$arguments',
        );
      }
      expect(connection.calls, isEmpty);
    });
  });

  group('widget enter', () {
    test('enters text in a field', () async {
      final exitCode = await run(
        ['widget', 'enter', 'a@b.c', '--label', 'email', '--submit'],
        {'widget': _field},
      );

      expect(exitCode, 0);
      expect(connection.calls.single.$1, 'enterText');
      expect(connection.calls.single.$2, {
        'label': 'email',
        'text': 'a@b.c',
        'submit': 'true',
      });
      expect(
        out.toString(),
        'Entered the text in TextField "Email" (id: 2).\n',
      );
    });

    test('keeps the text that the field is searched by', () async {
      connection = _FakeConnection({'widget': _field});
      await connection.enterText(const WidgetQuery(text: 'Email'), 'a@b.c');
      expect(connection.calls.single.$2, {
        'currentText': 'Email',
        'text': 'a@b.c',
      });
    });

    test('accepts an empty text, but not a missing one', () async {
      expect(await run(['widget', 'enter', ''], {'widget': _field}), 0);
      expect(connection.calls.single.$2, {'text': ''});
      expect(await run(['widget', 'enter']), ExitCode.usage.code);
    });
  });

  test('games says when there are none', () async {
    expect(await run(['games'], {'games': <Object>[]}), 0);
    expect(out.toString(), 'No games have been created yet.\n');
  });
}
