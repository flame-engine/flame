import 'dart:io';
import 'dart:typed_data';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:flame_cli/src/command_categories.dart';
import 'package:flame_cli/src/commands/flame_command.dart';
import 'package:flame_cli/src/commands/overlay_commands.dart';
import 'package:flame_cli/src/commands/widget_commands.dart';
import 'package:flame_cli/src/component_properties.dart';
import 'package:flame_cli/src/component_tree.dart';
import 'package:flame_cli/src/flame_cli_exception.dart';
import 'package:flame_cli/src/flame_connection.dart';
import 'package:flame_cli/src/game_responses.dart';
import 'package:flame_cli/src/positional_arguments.dart';
import 'package:io/io.dart';

/// The clock that the wait commands measure the timeout with and wait between
/// two checks with, which can be replaced to not depend on the real time.
class WaitClock() {
  /// Starts measuring the time, and returns a function that gives the time
  /// that has passed since then.
  Duration Function() start() {
    final stopwatch = Stopwatch()..start();
    return () => stopwatch.elapsed;
  }

  /// Waits for [duration] before the condition is checked again.
  Future<void> sleep(Duration duration) => Future<void>.delayed(duration);
}

/// Waits until a condition holds in the running game, or fails with
/// [ExitCode.tempFail] when it doesn't hold before the timeout.
class WaitCommand(
  StringSink out,
  Directory workingDirectory, {
  GameConnector? connect,
  WaitClock? clock,
}) extends Command<int> {
  this {
    final waitClock = clock ?? WaitClock();
    addSubcommand(
      _WaitComponentCommand(
        out,
        workingDirectory,
        connect: connect,
        clock: waitClock,
      ),
    );
    addSubcommand(
      _WaitOverlayCommand(
        out,
        workingDirectory,
        connect: connect,
        clock: waitClock,
      ),
    );
    addSubcommand(
      _WaitWidgetCommand(
        out,
        workingDirectory,
        connect: connect,
        clock: waitClock,
      ),
    );
    for (final paused in [true, false]) {
      addSubcommand(
        _WaitPausedCommand(
          out,
          workingDirectory,
          connect: connect,
          clock: waitClock,
          paused: paused,
        ),
      );
    }
  }

  @override
  String get name => 'wait';

  @override
  String get category => CommandCategories.observing;

  @override
  String get description =>
      'Wait until a component or a widget exists or is gone, an overlay is '
      'shown or hidden, or the game is paused or resumed. Exits with '
      '${ExitCode.tempFail.code} when the timeout is reached first.';
}

/// The outcome of checking the condition of a wait command once.
///
/// When the condition [holds], the [text] is printed, otherwise it describes
/// what was found instead, for the message on a timeout.
class _Check(
  final String text, {
  required final bool holds,
  final Object? json,
});

abstract class _WaitConditionCommand(
  super.out,
  super.workingDirectory, {
  required final WaitClock clock,
  super.connect,
  super.hasGameOption,
}) extends FlameCommand {
  this {
    argParser
      ..addOption(
        'timeout',
        abbr: 't',
        help:
            'The number of seconds to wait for the condition. With 0 the '
            'condition is checked once.',
        defaultsTo: '10',
      )
      ..addOption(
        'interval',
        abbr: 'i',
        help: 'The number of seconds between two checks of the condition.',
        defaultsTo: '0.2',
      );
  }

  /// What the command waits for, as it is shown when the timeout is reached.
  String get condition;

  /// Checks the condition once against the current state of the game.
  Future<_Check> check(FlameConnection connection);

  final bool _hasGameOption = hasGameOption;

  late Duration _timeout;
  late Duration _interval;

  @override
  void validate() {
    _timeout = _secondsOption('timeout', allowZero: true);
    _interval = _secondsOption('interval', allowZero: false);
  }

  Duration _secondsOption(String option, {required bool allowZero}) {
    final seconds = double.tryParse(argResults!.option(option)!);
    if (seconds == null ||
        !seconds.isFinite ||
        seconds < 0 ||
        (!allowZero && seconds == 0)) {
      throw UsageException(
        '--$option has to be a ${allowZero ? 'non-negative' : 'positive'} '
        'number of seconds.',
        usage,
      );
    }
    return Duration(microseconds: (seconds * 1000000).round());
  }

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    final elapsed = clock.start();
    while (true) {
      final left = _timeout - elapsed();
      final result = await _checkOrNoGame(connection).timeout(
        left > _interval ? left : _interval,
        onTimeout: () => throw FlameCliException(
          'Timed out after ${_formatSeconds(_timeout)} waiting for '
          '$condition, the game did not answer.',
          exitCode: ExitCode.tempFail,
        ),
      );
      if (result.holds) {
        writeResult(result.json, result.text);
        return ExitCode.success.code;
      }

      final remaining = _timeout - elapsed();
      if (remaining <= Duration.zero) {
        throw FlameCliException(
          'Timed out after ${_formatSeconds(_timeout)} waiting for '
          '$condition, ${result.text}.${await _checkedGame(connection)}',
          exitCode: ExitCode.tempFail,
        );
      }
      await clock.sleep(remaining < _interval ? remaining : _interval);
    }
  }

  /// Checks the condition, which doesn't hold as long as it is about a game
  /// and the app hasn't created one yet.
  Future<_Check> _checkOrNoGame(FlameConnection connection) async {
    try {
      return await check(connection);
    } on FlameCliException catch (error) {
      if (error.exitCode != ExitCode.data || !_hasGameOption) {
        rethrow;
      }
      if (!error.message.contains('No FlameGame has been created') &&
          !await _hasNoGames(connection)) {
        rethrow;
      }
      return _Check('no game has been created yet', holds: false);
    }
  }

  /// Whether the app has no games, which older versions of Flame can't tell.
  Future<bool> _hasNoGames(FlameConnection connection) async {
    try {
      final games = (await connection.call('getGames'))['games'];
      return games is List && games.isEmpty;
    } on FlameCliException {
      return false;
    }
  }

  /// A sentence that names the game that the condition was checked in, to be
  /// added to an error, or nothing if the game can't tell.
  Future<String> _checkedGame(FlameConnection connection) async {
    if (!_hasGameOption) {
      return '';
    }
    try {
      final games = await connection.getGames().timeout(_interval);
      final game = games.where((game) => game.isCurrent).firstOrNull;
      return game == null ? '' : ' The game that was checked is $game.';
    } on Exception {
      return '';
    }
  }
}

class _WaitComponentCommand(
  super.out,
  super.workingDirectory, {
  required super.clock,
  super.connect,
}) extends _WaitConditionCommand implements TakesPositionalArguments {
  this {
    argParser
      ..addOption(
        'id',
        help: 'Only match the component with this id.',
      )
      ..addMultiOption(
        'where',
        abbr: 'w',
        splitCommas: false,
        help:
            'Only match the components with an attribute that compares to a '
            'number like this, for example "position.x > 100". The '
            'attributes are position.x, position.y, size.x, size.y, scale.x, '
            'scale.y, angle and priority, and the operators are <, <=, >, '
            '>=, == and !=. Properties that the game has registered can be '
            'compared too, for example "health <= 0", "Player/velocity.x > 0" '
            'or "state == running". Can be given several times.',
      );
    _Quantity.addOptions(argParser, noun: 'components', example: 'component');
  }

  @override
  String get name => 'component';

  @override
  String get description =>
      'Wait until a component of a type that matches a regular expression '
      '(case insensitive) exists, until a number of them exist, or until '
      'none of them exist.';

  @override
  String get invocation => 'flame wait component [<type pattern>] [arguments]';

  RegExp? _type;
  String? _typeText;
  int? _id;
  late List<_AttributeCondition> _where;
  late List<PropertyCondition> _whereProperties;
  late _Quantity _quantity;

  @override
  void validate() {
    super.validate();
    _type = null;
    _typeText = null;
    _id = null;
    final rest = argResults!.rest;
    final id = argResults!.option('id');
    if (rest.length > 1 || (rest.isEmpty && id == null)) {
      throw UsageException(
        'Pass one regular expression for the type of the components, or the '
        'id of a component with --id.',
        usage,
      );
    }

    if (rest.isNotEmpty) {
      _typeText = rest.single;
      try {
        _type = RegExp(rest.single, caseSensitive: false);
      } on FormatException catch (error, stackTrace) {
        Error.throwWithStackTrace(
          UsageException(
            'The type pattern is not a valid regular expression: '
            '${error.message}',
            usage,
          ),
          stackTrace,
        );
      }
    }

    if (id != null) {
      _id = int.tryParse(id);
      if (_id == null) {
        throw UsageException('--id has to be an integer.', usage);
      }
    }

    _where = [];
    _whereProperties = [];
    for (final text in argResults!.multiOption('where')) {
      final attribute = _AttributeCondition.tryParse(text);
      final property = PropertyCondition.tryParse(text);
      if (attribute != null) {
        _where.add(attribute);
      } else if (property != null &&
          !_AttributeCondition.isAttribute(property.reference)) {
        _whereProperties.add(property);
      } else {
        throw UsageException(
          '--where has to be an attribute, an operator and a number, for '
          'example "position.x > 100", or a property of the game and a value, '
          'for example "state == running", got "$text".',
          usage,
        );
      }
    }

    _quantity = _Quantity.parse(this);
  }

  String get _filter {
    return [
      if (_typeText != null) 'a type matching $_typeText',
      if (_id != null) 'the id $_id',
      ..._where.map((condition) => condition.text),
      ..._whereProperties.map((condition) => condition.text),
    ].join(' and ');
  }

  @override
  String get condition => '${_quantity.describe('component')} with $_filter';

  bool _matches(ComponentNode node) {
    return (_type?.hasMatch(node.name) ?? true) &&
        (_id == null || node.id == _id) &&
        _where.every((condition) => condition.holdsFor(node.attributes));
  }

  /// The [candidates] whose properties fulfill all the conditions, and the
  /// first reason why that isn't known for certain, if there is one.
  ///
  /// The properties aren't in the component tree, so there is one request for
  /// every candidate, which are the components that everything else matches.
  Future<(List<ComponentNode>, String?)> _filterByProperties(
    FlameConnection connection,
    List<ComponentNode> candidates,
  ) async {
    final sections = await Future.wait([
      for (final node in candidates) _sectionsOf(connection, node.id),
    ]);
    final results = [
      for (final (index, node) in candidates.indexed)
        // The component can have been removed since the tree was read.
        if (sections[index] case final sections?)
          (node, [for (final c in _whereProperties) c.check(sections)]),
    ];

    String? problem;
    for (final (index, condition) in _whereProperties.indexed) {
      final checks = [
        for (final (node, checks) in results) (node, checks[index]),
      ];
      for (final (node, check) in checks) {
        if (check.problem case final reason?) {
          problem ??= 'and for ${node.name} (id: ${node.id}) $reason';
        }
      }
      // It is most likely misspelled, and not a reason to be gone.
      if (checks.isNotEmpty && checks.every((check) => check.$2.isMissing)) {
        problem ??=
            'and none of the components has the property '
            '${condition.reference}';
      }
    }
    return (
      [
        for (final (node, checks) in results)
          if (checks.every((check) => check.holds)) node,
      ],
      problem,
    );
  }

  /// The sections of the component with the given [id], or null if it doesn't
  /// exist anymore.
  Future<List<ComponentSection>?> _sectionsOf(
    FlameConnection connection,
    int id,
  ) async {
    try {
      return await connection.getComponentSections(id);
    } on FlameCliException catch (error) {
      // Without a game the condition is about the next one instead.
      if (error.exitCode != ExitCode.data ||
          error.message.contains('No FlameGame has been created')) {
        rethrow;
      }
      return null;
    }
  }

  @override
  Future<_Check> check(FlameConnection connection) async {
    final tree = await connection.getComponentTree();
    var matches = tree == null
        ? const <ComponentNode>[]
        : findComponentNodes(tree, _matches);
    String? problem;
    if (_whereProperties.isNotEmpty) {
      (matches, problem) = await _filterByProperties(connection, matches);
    }
    final count = matches.length;
    final isUncertain = problem != null && _quantity.isExact;
    if (isUncertain || !_quantity.holdsFor(count)) {
      return _Check(['found $count', ?problem].join(', '), holds: false);
    }

    final noun = count == 1 ? 'component' : 'components';
    final text = count == 0
        ? 'Found no components with $_filter.'
        : [
            'Found $count $noun with $_filter:',
            for (final node in matches)
              formatComponentTree(node, maxDepth: 0).trimRight(),
          ].join('\n');
    return _Check(
      text,
      holds: true,
      json: {
        'components': [
          for (final node in matches) node.toJson()..remove('children'),
        ],
      },
    );
  }
}

class _WaitWidgetCommand(
  super.out,
  super.workingDirectory, {
  required super.clock,
  super.connect,
}) extends _WaitConditionCommand {
  this : super(hasGameOption: false) {
    addWidgetOptions(argParser, verb: 'Wait for');
    _Quantity.addOptions(argParser, noun: 'widgets', example: 'dialog');
  }

  @override
  String get name => 'widget';

  @override
  String get description =>
      'Wait until a visible Flutter widget with a text, key, type or id '
      'exists, until a number of them exist, or until none of them exist.';

  @override
  String get invocation => 'flame wait widget --text <text> [arguments]';

  late WidgetQuery _query;
  late _Quantity _quantity;

  @override
  void validate() {
    super.validate();
    _query = widgetQuery(this);
    if (_query.isEmpty) {
      throw UsageException(
        'Pass the --text, --key, --type or --id of the widget.',
        usage,
      );
    }
    _quantity = _Quantity.parse(this);
  }

  @override
  String get condition => '${_quantity.describe('widget')} with $_query';

  @override
  Future<_Check> check(FlameConnection connection) async {
    final widgets = await connection.getWidgets(query: _query);
    final count = widgets.length;
    if (!_quantity.holdsFor(count)) {
      return _Check('found $count', holds: false);
    }
    return _Check(
      count == 0
          ? 'Found no widgets with $_query.'
          : [
              'Found $count ${count == 1 ? 'widget' : 'widgets'} with $_query:',
              ...widgets.map(formatWidget),
            ].join('\n'),
      holds: true,
      json: {
        'widgets': [for (final widget in widgets) widget.toJson()],
      },
    );
  }
}

class _WaitOverlayCommand(
  super.out,
  super.workingDirectory, {
  required super.clock,
  super.connect,
}) extends _WaitConditionCommand implements TakesPositionalArguments {
  this {
    argParser.addFlag(
      'hidden',
      negatable: false,
      help: 'Wait until the overlay is hidden instead of shown.',
    );
  }

  @override
  String get name => 'overlay';

  @override
  String get description => 'Wait until an overlay is shown or hidden.';

  @override
  String get invocation => 'flame wait overlay <overlay name> [arguments]';

  late String _overlay;

  bool get _shown => !argResults!.flag('hidden');

  @override
  void validate() {
    super.validate();
    _overlay = overlayNameArgument(this);
  }

  @override
  String get condition =>
      'the overlay $_overlay to be ${_shown ? 'shown' : 'hidden'}';

  @override
  Future<_Check> check(FlameConnection connection) async {
    final overlays = await connection.getOverlays();
    final active = overlays.active;
    if (!overlays.registered.contains(_overlay)) {
      throw FlameCliException(
        'Unknown overlay: $_overlay, use the overlays command to list them.'
        '${await _checkedGame(connection)}',
        exitCode: ExitCode.data,
      );
    }

    if (active.contains(_overlay) != _shown) {
      return _Check(
        active.isEmpty
            ? 'no overlays are shown'
            : 'the shown overlays are ${active.join(', ')}',
        holds: false,
      );
    }
    return _Check(
      'The overlay $_overlay is ${_shown ? 'shown' : 'hidden'}.',
      holds: true,
      json: overlays.toJson(),
    );
  }
}

class _WaitPausedCommand(
  super.out,
  super.workingDirectory, {
  required super.clock,
  required final bool paused,
  super.connect,
}) extends _WaitConditionCommand {
  @override
  String get name => paused ? 'paused' : 'resumed';

  @override
  String get description => paused
      ? 'Wait until the game loop is paused.'
      : 'Wait until the game loop is running.';

  @override
  String get condition => 'the game to be ${paused ? 'paused' : 'running'}';

  @override
  Future<_Check> check(FlameConnection connection) async {
    final isPaused = await connection.getPaused();
    if (isPaused != paused) {
      return _Check('it is ${isPaused ? 'paused' : 'running'}', holds: false);
    }
    return _Check(
      'The game is ${isPaused ? 'paused' : 'running'}.',
      holds: true,
      json: {'paused': isPaused},
    );
  }
}

/// How many components or widgets have to match, which is at least one when
/// none of the options from [addOptions] is given.
class _Quantity._(final int? _exact, final int _minimum) {
  static void addOptions(
    ArgParser argParser, {
    required String noun,
    required String example,
  }) {
    argParser
      ..addOption(
        'count',
        abbr: 'n',
        help: 'Wait until exactly this number of $noun match.',
      )
      ..addOption(
        'at-least',
        help: 'Wait until at least this number of $noun match.',
      )
      ..addFlag(
        'gone',
        negatable: false,
        help:
            'Wait until no $noun match, for example until a $example has been '
            'removed.',
      );
  }

  factory _Quantity.parse(Command<int> command) {
    final results = command.argResults!;
    final count = results.option('count');
    final atLeast = results.option('at-least');
    final gone = results.flag('gone');
    if ([count, atLeast].nonNulls.length + (gone ? 1 : 0) > 1) {
      throw UsageException(
        'Pass only one of --count, --at-least and --gone.',
        command.usage,
      );
    }
    if (gone) {
      return _Quantity._(0, 0);
    }
    if (count != null) {
      final exact = int.tryParse(count);
      if (exact == null || exact < 0) {
        throw UsageException(
          '--count has to be a non-negative integer.',
          command.usage,
        );
      }
      return _Quantity._(exact, 0);
    }
    final minimum = int.tryParse(atLeast ?? '1');
    if (minimum == null || minimum < 1) {
      throw UsageException(
        '--at-least has to be a positive integer.',
        command.usage,
      );
    }
    return _Quantity._(null, minimum);
  }

  /// Whether there can also be too many of them.
  bool get isExact => _exact != null;

  bool holdsFor(int count) {
    return _exact == null ? count >= _minimum : count == _exact;
  }

  /// Describes the number of things that are called [noun].
  String describe(String noun) {
    return switch ((_exact, _minimum)) {
      (0, _) => 'no ${noun}s',
      (1, _) => 'exactly 1 $noun',
      (final int exact, _) => 'exactly $exact ${noun}s',
      (null, 1) => 'a $noun',
      (null, final minimum) => 'at least $minimum ${noun}s',
    };
  }
}

/// A comparison of a numeric attribute of a component with a number, as it
/// is given to `--where`.
class _AttributeCondition._(
  final String text,
  final double? Function(ComponentAttributes attributes) _read,
  final String _operator,
  final double _value,
) {
  static final _pattern = RegExp(
    r'^\s*([a-z]+(?:\.[xy])?)\s*(<=|>=|==|!=|<|>)\s*(\S+)\s*$',
  );

  /// The vector attributes, whose values are float32 in the game.
  static final _vectors =
      <String, double? Function(ComponentAttributes attributes)>{
        'position.x': (attributes) => attributes.position?.x,
        'position.y': (attributes) => attributes.position?.y,
        'size.x': (attributes) => attributes.size?.x,
        'size.y': (attributes) => attributes.size?.y,
        'scale.x': (attributes) => attributes.scale?.x,
        'scale.y': (attributes) => attributes.scale?.y,
      };

  static final _numbers =
      <String, double? Function(ComponentAttributes attributes)>{
        'angle': (attributes) => attributes.angle,
        'priority': (attributes) => attributes.priority?.toDouble(),
      };

  static final _attribute = RegExp(
    r'^(position|size|scale|angle|priority)(\.[xy])?$',
  );

  /// Whether [name] is meant to be an attribute, and not a property of the
  /// game, which can only have such a name together with its section.
  static bool isAttribute(String name) => _attribute.hasMatch(name);

  static _AttributeCondition? tryParse(String text) {
    final match = _pattern.firstMatch(text);
    if (match == null) {
      return null;
    }
    final name = match[1]!;
    final vector = _vectors[name];
    final read = vector ?? _numbers[name];
    final number = double.tryParse(match[3]!);
    final value = vector == null || number == null
        ? number
        : Float32List.fromList([number]).first;
    if (read == null || value == null || !value.isFinite) {
      return null;
    }
    return _AttributeCondition._(
      '$name ${match[2]} ${match[3]}',
      read,
      match[2]!,
      value,
    );
  }

  bool holdsFor(ComponentAttributes attributes) {
    final actual = _read(attributes);
    if (actual == null) {
      return false;
    }
    return switch (_operator) {
      '<' => actual < _value,
      '<=' => actual <= _value,
      '>' => actual > _value,
      '>=' => actual >= _value,
      '==' => actual == _value,
      _ => actual != _value,
    };
  }
}

String _formatSeconds(Duration duration) {
  final seconds = duration.inMicroseconds / Duration.microsecondsPerSecond;
  final text = seconds == seconds.roundToDouble()
      ? seconds.toInt().toString()
      : seconds.toString();
  return '$text ${seconds == 1 ? 'second' : 'seconds'}';
}
