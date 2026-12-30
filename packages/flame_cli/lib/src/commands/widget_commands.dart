import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:flame_cli/src/command_categories.dart';
import 'package:flame_cli/src/commands/flame_command.dart';
import 'package:flame_cli/src/commands/input_commands.dart'
    show formatCoordinate, parsePosition;
import 'package:flame_cli/src/flame_connection.dart';
import 'package:flame_cli/src/game_responses.dart';
import 'package:flame_cli/src/json_output.dart';
import 'package:flame_cli/src/positional_arguments.dart';
import 'package:io/io.dart';

/// Lists the Flutter widgets that the app shows, such as its texts, buttons
/// and text fields.
class WidgetsCommand(super.out, super.workingDirectory) extends FlameCommand {
  this : super(hasGameOption: false) {
    addWidgetOptions(argParser, verb: 'List');
    argParser.addFlag(
      'off-screen',
      negatable: false,
      help:
          'Also list the widgets that are not visible, for example because '
          'they are scrolled out of view.',
    );
  }

  @override
  String get name => 'widgets';

  @override
  String get category => CommandCategories.observing;

  @override
  String get description =>
      'List the texts, buttons and text fields that the app shows around and '
      'on top of the game, or the widgets with a text, key or type.';

  late WidgetQuery _query;

  @override
  void validate() => _query = widgetQuery(this);

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    final widgets = await connection.getWidgets(
      query: _query,
      offScreen: argResults!.flag('off-screen'),
    );
    if (jsonOutput) {
      out.writeln(
        toJsonOutput({
          'widgets': [for (final widget in widgets) widget.toJson()],
        }),
      );
    } else if (widgets.isEmpty) {
      out.writeln('No widgets were found.');
    } else {
      for (final widget in widgets) {
        out.writeln(formatWidget(widget));
      }
    }
    return ExitCode.success.code;
  }
}

/// Taps the widgets of the app and enters text in them.
class WidgetCommand(StringSink out, Directory workingDirectory)
    extends Command<int> {
  this {
    addSubcommand(_TapWidgetCommand(out, workingDirectory));
    addSubcommand(_EnterTextCommand(out, workingDirectory));
  }

  @override
  String get name => 'widget';

  @override
  String get category => CommandCategories.playing;

  @override
  String get description =>
      'Tap a Flutter widget, or enter text in a text field, to use the menus, '
      'forms and dialogs of the app.';
}

class _TapWidgetCommand(super.out, super.workingDirectory)
    extends FlameCommand
    implements TakesPositionalArguments {
  this : super(hasGameOption: false) {
    addWidgetOptions(argParser, verb: 'Tap');
    addWidgetIndexOption(argParser);
  }

  @override
  String get name => 'tap';

  @override
  String get description =>
      'Tap a widget, which is scrolled into view if needed, or a position in '
      'the app, in the same coordinates as a snapshot with --app.';

  @override
  String get invocation =>
      'flame widget tap --text <text>\n'
      '       flame widget tap <x,y>';

  late WidgetQuery _query;
  late Vector2? _position;

  @override
  void validate() {
    _query = widgetQuery(this);
    final rest = argResults!.rest;
    final hasQuery = !_query.isEmpty || _query.index != null;
    if (rest.length != (hasQuery ? 0 : 1)) {
      throw UsageException(
        'Pass one position as x,y, or a widget with --text, --key, --type, '
        '--id or --index.',
        usage,
      );
    }
    _position = hasQuery ? null : parsePosition(this, rest.single);
  }

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    var position = _position;
    WidgetInfo? widget;
    if (position == null) {
      (:widget, :position) = await connection.tapWidget(_query);
    } else {
      await connection.tapApp(position);
    }
    final at =
        '${formatCoordinate(position.x)},${formatCoordinate(position.y)}';
    writeResult(
      {
        'position': {'x': position.x, 'y': position.y},
        'widget': ?widget?.toJson(),
      },
      widget == null ? 'Tapped at $at.' : 'Tapped $widget at $at.',
    );
    return ExitCode.success.code;
  }
}

class _EnterTextCommand(super.out, super.workingDirectory)
    extends FlameCommand
    implements TakesPositionalArguments {
  this : super(hasGameOption: false) {
    argParser
      ..addOption(
        'label',
        help:
            'Enter the text in the field with this label, hint or '
            'placeholder, without regard to case. A part of it is enough '
            'when no field has exactly this label.',
      )
      ..addOption(
        'key',
        help: 'Enter the text in the field with this ValueKey.',
      )
      ..addOption(
        'id',
        help: 'Enter the text in the field with this id.',
      )
      ..addFlag(
        'exact',
        negatable: false,
        help: 'Only match the --label as a whole.',
      )
      ..addFlag(
        'submit',
        abbr: 's',
        negatable: false,
        help:
            'Press the action button of the keyboard afterwards, which '
            'submits the field.',
      );
    addWidgetIndexOption(argParser);
  }

  @override
  String get name => 'enter';

  @override
  String get description =>
      'Replace the content of a text field, which is the focused one unless '
      'another one is chosen.';

  @override
  String get invocation =>
      'flame widget enter <text> [--label <label>] [arguments]';

  late WidgetQuery _query;
  late String _text;

  @override
  void validate() {
    final rest = argResults!.rest;
    if (rest.length != 1) {
      throw UsageException(
        'Pass one text to enter, in quotes if it has spaces.',
        usage,
      );
    }
    _text = rest.single;
    _query = widgetQuery(this);
  }

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    final field = await connection.enterText(
      _query,
      _text,
      submit: argResults!.flag('submit'),
    );
    writeResult(
      {'widget': field.toJson()},
      'Entered the text in $field.',
    );
    return ExitCode.success.code;
  }
}

/// Adds the options that choose widgets, which [widgetQuery] reads.
void addWidgetOptions(ArgParser argParser, {required String verb}) {
  argParser
    ..addOption(
      'text',
      help:
          '$verb a widget with this text or label, without regard to case. A '
          'part of it is enough when no widget has exactly this text.',
    )
    ..addOption(
      'key',
      help: '$verb a widget with a ValueKey that has this value.',
    )
    ..addOption(
      'type',
      help:
          '$verb a widget of this type, for example FilledButton. Together '
          'with --text the text can also be somewhere within the widget.',
    )
    ..addOption(
      'id',
      help: '$verb the widget with this id, from the widgets command.',
    )
    ..addFlag(
      'exact',
      negatable: false,
      help: 'Only match the --text as a whole.',
    );
}

/// Adds the option that chooses between several matching widgets.
void addWidgetIndexOption(ArgParser argParser) {
  argParser.addOption(
    'index',
    help:
        'Which one of the matching widgets to use, counted from 0 in the '
        'order that the widgets command lists them.',
  );
}

/// Reads the options of [command] that choose widgets.
WidgetQuery widgetQuery(Command<int> command) {
  final results = command.argResults!;
  String? option(String name) {
    return results.options.contains(name) ? results.option(name) : null;
  }

  int? integer(String name) {
    final value = option(name);
    final result = value == null ? null : int.tryParse(value);
    if (value != null && (result == null || result < 0)) {
      throw UsageException(
        '--$name has to be a non-negative integer.',
        command.usage,
      );
    }
    return result;
  }

  return WidgetQuery(
    id: integer('id'),
    key: option('key'),
    type: option('type'),
    text: option('text'),
    label: option('label'),
    exact: results.flag('exact'),
    index: integer('index'),
  );
}

/// Formats a widget as one line, for example
/// `FilledButton "Log in" (id: 1) position 100,200, size 120,48`.
String formatWidget(WidgetInfo widget) {
  String vector(Vector2 value) {
    return '${formatCoordinate(value.x)},${formatCoordinate(value.y)}';
  }

  final isControl = widget.enabled != null;
  final details = [
    if (widget.key case final key?) 'key $key',
    if (widget.value case final value?) 'value ${json.encode(value)}',
    if (widget.position case final position?) 'position ${vector(position)}',
    if (widget.size case final size?) 'size ${vector(size)}',
    if (widget.checked == true) 'checked',
    if (widget.checked == false) 'unchecked',
    if (widget.selected) 'selected',
    if (widget.focused ?? false) 'focused',
    if (widget.enabled == false)
      'disabled'
    else if (widget.readOnly)
      'read-only',
    if (!widget.visible)
      'not visible'
    else if (isControl && !widget.hittable)
      'covered',
  ];
  return '$widget ${details.join(', ')}'.trimRight();
}
