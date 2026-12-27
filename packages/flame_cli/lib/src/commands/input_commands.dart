import 'dart:io';
import 'dart:math';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:flame_cli/src/command_categories.dart';
import 'package:flame_cli/src/commands/flame_command.dart';
import 'package:flame_cli/src/flame_connection.dart';
import 'package:flame_cli/src/game_responses.dart';
import 'package:flame_cli/src/positional_arguments.dart';
import 'package:io/io.dart';

/// Sends taps, drags, pinches, scrolls and key presses to the game.
class InputCommand(StringSink out, Directory workingDirectory)
    extends Command<int> {
  this {
    addSubcommand(_TapCommand(out, workingDirectory));
    addSubcommand(_DragCommand(out, workingDirectory));
    addSubcommand(_PinchCommand(out, workingDirectory));
    addSubcommand(_ScrollCommand(out, workingDirectory));
    addSubcommand(_KeyCommand(out, workingDirectory));
  }

  @override
  String get name => 'input';

  @override
  String get category => CommandCategories.playing;

  @override
  String get description =>
      'Send a tap, a drag, a pinch, a scroll or a key press to the game, to '
      'play it from the terminal.';
}

/// An input command for a pointer, which would go to the widget on top of the
/// game on a real device if there is one.
abstract class _PointerCommand(super.out, super.workingDirectory)
    extends FlameCommand
    implements TakesPositionalArguments {
  this {
    argParser
      ..addFlag(
        'world',
        abbr: 'w',
        negatable: false,
        help:
            'The positions are in the coordinates of the world instead of the '
            'canvas. They have to be visible through the camera.',
      )
      ..addOption(
        'camera',
        help:
            'With --world, the id or the name of the ComponentKey of the '
            'camera that shows the world, instead of the camera of the game.',
      )
      ..addFlag(
        'hit-test',
        negatable: false,
        help:
            'Fail without sending the input if a Flutter widget on top of the '
            'game, such as a dialog, would receive it on a real device. '
            'Without this the input is sent to the game anyway, with a '
            'warning.',
      );
  }

  bool get _isWorld => argResults!.flag('world');
  bool get _hitTest => argResults!.flag('hit-test');

  /// Parses a target, whose position is in the world with `--world`.
  InputTarget _parseTarget({
    required String? position,
    required String? component,
    required String? anchor,
  }) {
    final camera = argResults!.option('camera');
    if (camera != null && !_isWorld) {
      throw UsageException('--camera needs --world.', usage);
    }
    return InputTarget.parse(
      this,
      position: position,
      component: component,
      anchor: anchor,
      isWorld: _isWorld,
      camera: camera,
    );
  }

  /// Prints the [result] or the [text], with a warning if the input was
  /// [blockedBy] a widget.
  void _writeInput(
    Map<String, Object?> result,
    String text, {
    required String? blockedBy,
  }) {
    writeResult(
      {...result, 'blockedBy': ?blockedBy},
      blockedBy == null
          ? text
          : '$text\nWarning: a real touch would have gone to $blockedBy '
                'instead of the game. Pass --hit-test to not send the input '
                'in that case.',
    );
  }
}

/// Adds the options for how a gesture is spread over time.
void _addTimingOptions(ArgParser argParser, String gesture) {
  argParser
    ..addOption(
      'duration',
      abbr: 'd',
      help:
          'The number of seconds that the $gesture takes, for example 0.5. It '
          'then ends with the velocity that it had. By default all the events '
          'are sent at once and the velocity is zero.',
    )
    ..addOption(
      'steps',
      abbr: 's',
      help:
          'The number of updates between the start and the end. The default '
          'is 10, or 60 per second with --duration.',
    );
}

/// Parses the options from [_addTimingOptions].
({int steps, double duration}) _parseTiming(Command<int> command) {
  final durationOption = command.argResults!.option('duration');
  final duration = durationOption == null
      ? 0.0
      : positiveNumber(command, 'duration', durationOption);
  final stepsOption = command.argResults!.option('steps');
  final steps = stepsOption == null
      ? (duration == 0 ? 10 : max(1, (duration * 60).round()))
      : int.tryParse(stepsOption);
  if (steps == null || steps < 1) {
    throw UsageException(
      '--steps has to be a positive integer.',
      command.usage,
    );
  }
  return (steps: steps, duration: duration);
}

/// An input command for a single point, given as a position or a component.
abstract class _PointCommand(
  super.out,
  super.workingDirectory, {
  required String action,
}) extends _PointerCommand {
  this {
    argParser
      ..addOption(
        'component',
        abbr: 'c',
        help:
            '$action a component instead of a position: its id, from the tree '
            'command, or the name of its ComponentKey.',
      )
      ..addOption(
        'anchor',
        abbr: 'a',
        help:
            'The point of the component, as a name like center or topLeft, or '
            'as x,y between 0 and 1.',
        defaultsTo: 'center',
      );
  }

  late InputTarget _target;

  @override
  void validate() {
    final rest = argResults!.rest;
    final component = argResults!.option('component');
    if (rest.length != (component == null ? 1 : 0)) {
      throw UsageException(
        'Pass one position as x,y, or a component with --component.',
        usage,
      );
    }
    _target = _parseTarget(
      position: rest.firstOrNull,
      component: component,
      anchor: anchorOption(this, 'anchor', component),
    );
  }

  Map<String, Object?> _targetJson(Vector2 position) {
    return {
      'position': _positionJson(position),
      if (_target.worldPosition case final worldPosition?)
        'worldPosition': _positionJson(worldPosition),
      'component': ?_target.component?.toJson(),
    };
  }
}

class _TapCommand(super.out, super.workingDirectory) extends _PointCommand {
  this : super(action: 'Tap');

  @override
  String get name => 'tap';

  @override
  String get description =>
      'Tap the game at a position, in the same coordinates as a snapshot or '
      'in the world, or on a component.';

  @override
  String get invocation =>
      'flame input tap <x,y> [--world]\n'
      '       flame input tap --component <id or key> [--anchor <anchor>]';

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    final position = await _target.resolve(connection);
    final blockedBy = await connection.tap(position, hitTest: _hitTest);
    final at = _target.position == null ? '' : 'at ';
    _writeInput(
      {'input': 'tap', ..._targetJson(position)},
      'Tapped $at${_target.describe(position)}.',
      blockedBy: blockedBy,
    );
    return ExitCode.success.code;
  }
}

class _PinchCommand(super.out, super.workingDirectory) extends _PointCommand {
  this : super(action: 'Pinch') {
    argParser
      ..addOption(
        'scale',
        help:
            'How much the distance between the fingers changes. More than 1 '
            'moves them apart, which usually zooms in.',
        defaultsTo: '1',
      )
      ..addOption(
        'rotation',
        abbr: 'r',
        help: 'How much the fingers rotate, in radians.',
        defaultsTo: '0',
      )
      ..addOption(
        'move',
        help:
            'How much the point between the fingers moves on the canvas, as '
            'x,y.',
        defaultsTo: '0,0',
      );
    _addTimingOptions(argParser, 'pinch');
  }

  @override
  String get name => 'pinch';

  @override
  String get description =>
      'Pinch with two fingers around a position or a component, to scale, '
      'rotate and move.';

  @override
  String get invocation =>
      'flame input pinch <x,y> --scale <factor> [--world]\n'
      '       flame input pinch --component <id or key> --scale <factor>';

  late double _scale;
  late double _rotation;
  late Vector2 _move;
  late ({int steps, double duration}) _timing;

  @override
  void validate() {
    super.validate();
    final arguments = argResults!;
    if (!['scale', 'rotation', 'move'].any(arguments.wasParsed)) {
      throw UsageException(
        'Pass at least one of --scale, --rotation and --move.',
        usage,
      );
    }
    _scale = positiveNumber(this, 'scale', arguments.option('scale')!);
    final rotation = double.tryParse(arguments.option('rotation')!);
    if (rotation == null || !rotation.isFinite) {
      throw UsageException('--rotation has to be a number.', usage);
    }
    _rotation = rotation;
    _move = parsePosition(this, arguments.option('move')!);
    _timing = _parseTiming(this);
  }

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    final position = await _target.resolve(connection);
    final (:steps, :duration) = _timing;
    final blockedBy = await connection.pinch(
      position,
      scale: _scale,
      rotation: _rotation,
      move: _move,
      steps: steps,
      duration: duration,
      hitTest: _hitTest,
    );
    _writeInput(
      {
        'input': 'pinch',
        ..._targetJson(position),
        'scale': _scale,
        'rotation': _rotation,
        'move': _positionJson(_move),
        'steps': steps,
        if (duration > 0) 'duration': duration,
      },
      'Pinched around ${_target.describe(position)} with the scale $_scale.',
      blockedBy: blockedBy,
    );
    return ExitCode.success.code;
  }
}

class _ScrollCommand(super.out, super.workingDirectory) extends _PointCommand {
  this : super(action: 'Scroll on') {
    argParser.addOption(
      'by',
      abbr: 'b',
      help:
          'How much to scroll, as x,y in logical pixels, where positive '
          'numbers scroll to the right and down. A step of a mouse wheel is '
          'often around 100. Required.',
    );
  }

  @override
  String get name => 'scroll';

  @override
  String get description =>
      'Scroll at a position or on a component, like with a mouse wheel.';

  @override
  String get invocation =>
      'flame input scroll <x,y> --by <x,y> [--world]\n'
      '       flame input scroll --component <id or key> --by <x,y>';

  late Vector2 _delta;

  @override
  void validate() {
    super.validate();
    final delta = argResults!.option('by');
    if (delta == null) {
      throw UsageException('Pass how much to scroll with --by.', usage);
    }
    _delta = parsePosition(this, delta);
  }

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    final position = await _target.resolve(connection);
    final blockedBy = await connection.scroll(
      position,
      _delta,
      hitTest: _hitTest,
    );
    final by = '${formatCoordinate(_delta.x)},${formatCoordinate(_delta.y)}';
    _writeInput(
      {
        'input': 'scroll',
        ..._targetJson(position),
        'delta': _positionJson(_delta),
      },
      'Scrolled by $by at ${_target.describe(position)}.',
      blockedBy: blockedBy,
    );
    return ExitCode.success.code;
  }
}

class _DragCommand(super.out, super.workingDirectory) extends _PointerCommand {
  this {
    argParser
      ..addOption(
        'from-component',
        help:
            'Start the drag on a component instead of a position: its id, '
            'from the tree command, or the name of its ComponentKey.',
      )
      ..addOption(
        'to-component',
        help:
            'End the drag on a component instead of a position: its id, '
            'from the tree command, or the name of its ComponentKey.',
      )
      ..addOption(
        'from-anchor',
        help:
            'The point of the component that the drag starts on, as a name '
            'like center or topLeft, or as x,y between 0 and 1.',
        defaultsTo: 'center',
      )
      ..addOption(
        'to-anchor',
        help:
            'The point of the component that the drag ends on, as a name '
            'like center or topLeft, or as x,y between 0 and 1.',
        defaultsTo: 'center',
      );
    _addTimingOptions(argParser, 'drag');
  }

  @override
  String get name => 'drag';

  @override
  String get description =>
      'Drag across the game from one position to another, in the same '
      'coordinates as a snapshot or in the world, or from or to a component.';

  @override
  String get invocation =>
      'flame input drag <from x,y> <to x,y> [--world]\n'
      '       flame input drag --from-component <id or key> <to x,y>\n'
      '       flame input drag <from x,y> --to-component <id or key>\n'
      '       flame input drag --from-component <id or key> '
      '--to-component <id or key>';

  late InputTarget _from;
  late InputTarget _to;
  late ({int steps, double duration}) _timing;

  @override
  void validate() {
    final rest = [...argResults!.rest];
    final fromComponent = argResults!.option('from-component');
    final toComponent = argResults!.option('to-component');
    final componentCount = [fromComponent, toComponent].nonNulls.length;
    if (rest.length != 2 - componentCount) {
      throw UsageException(
        'Pass two positions as x,y, from and to, where --from-component or '
        '--to-component replaces one of them.',
        usage,
      );
    }
    _from = _parseTarget(
      position: fromComponent == null ? rest.removeAt(0) : null,
      component: fromComponent,
      anchor: anchorOption(this, 'from-anchor', fromComponent),
    );
    _to = _parseTarget(
      position: toComponent == null ? rest.removeAt(0) : null,
      component: toComponent,
      anchor: anchorOption(this, 'to-anchor', toComponent),
    );
    _timing = _parseTiming(this);
  }

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    final from = await _from.resolve(connection);
    final to = await _to.resolve(connection);
    final (:steps, :duration) = _timing;
    final blockedBy = await connection.drag(
      from,
      to,
      steps: steps,
      duration: duration,
      hitTest: _hitTest,
    );
    _writeInput(
      {
        'input': 'drag',
        'from': _positionJson(from),
        'to': _positionJson(to),
        'fromComponent': ?_from.component?.toJson(),
        'toComponent': ?_to.component?.toJson(),
        if (_from.worldPosition case final worldPosition?)
          'fromWorldPosition': _positionJson(worldPosition),
        if (_to.worldPosition case final worldPosition?)
          'toWorldPosition': _positionJson(worldPosition),
        'steps': steps,
        if (duration > 0) 'duration': duration,
      },
      'Dragged from ${_from.describe(from)} to ${_to.describe(to)}.',
      blockedBy: blockedBy,
    );
    return ExitCode.success.code;
  }
}

/// Reads the anchor option [name], which is only allowed together with a
/// [component].
String? anchorOption(Command<int> command, String name, String? component) {
  if (!command.argResults!.wasParsed(name)) {
    return null;
  }
  if (component == null) {
    throw UsageException(
      '--$name can only be used together with a component.',
      command.usage,
    );
  }
  return command.argResults!.option(name);
}

class _KeyCommand(super.out, super.workingDirectory)
    extends FlameCommand
    implements TakesPositionalArguments {
  this {
    argParser
      ..addFlag(
        'down',
        negatable: false,
        help: 'Only press the key down, without releasing it.',
      )
      ..addFlag(
        'up',
        negatable: false,
        help: 'Only release the key.',
      );
  }

  @override
  String get name => 'key';

  @override
  String get description =>
      'Press and release a key, such as space, enter, arrowLeft or a.';

  @override
  String get invocation => 'flame input key <key name>';

  late String _key;
  late KeyAction _action;

  @override
  void validate() {
    final rest = argResults!.rest;
    if (rest.length != 1) {
      throw UsageException('Pass the name of one key.', usage);
    }
    _key = rest.single;
    final down = argResults!.flag('down');
    final up = argResults!.flag('up');
    if (down && up) {
      throw UsageException('Pass either --down or --up, not both.', usage);
    }
    _action = down
        ? KeyAction.down
        : up
        ? KeyAction.up
        : KeyAction.press;
  }

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    await connection.key(_key, action: _action);
    writeResult(
      {'input': 'key', 'key': _key, 'action': _action.name},
      switch (_action) {
        KeyAction.down => 'Pressed $_key down.',
        KeyAction.up => 'Released $_key.',
        KeyAction.press => 'Pressed $_key.',
      },
    );
    return ExitCode.success.code;
  }
}

/// A point that input is sent to, given either as a [position] in canvas
/// coordinates, as a [worldPosition] or as a [component], where the canvas
/// position of the last two is looked up in the game.
///
/// The [anchor] is the point within the [component], where the game uses the
/// center when it is not given.
class InputTarget._({
  final Vector2? position,
  final Vector2? worldPosition,
  final ComponentReference? component,
  final String? anchor,
  final String? camera,
}) {
  /// Creates a target from a [position] given as `x,y`, or from a
  /// [component] with an optional [anchor] when no position is given.
  ///
  /// With [isWorld] the position is in the world, which is seen through the
  /// [camera] with the given id or key, or through the camera of the game.
  ///
  /// Throws a [UsageException] for [command] when the position or the anchor
  /// is invalid.
  factory InputTarget.parse(
    Command<int> command, {
    String? position,
    String? component,
    String? anchor,
    bool isWorld = false,
    String? camera,
  }) {
    if (component != null) {
      if (anchor != null && !_isAnchor(anchor)) {
        throw UsageException(
          'An anchor has to be a name like center, or two numbers separated '
          'by a comma, got $anchor.',
          command.usage,
        );
      }
      return InputTarget._(
        component: ComponentReference.parse(component),
        anchor: anchor,
      );
    }
    final parsed = parsePosition(command, position!);
    return isWorld
        ? InputTarget._(worldPosition: parsed, camera: camera)
        : InputTarget._(position: parsed);
  }

  /// Returns the [position], or asks the game through [connection] where the
  /// [worldPosition] or the [component] is on the canvas.
  Future<Vector2> resolve(FlameConnection connection) async {
    if (position case final position?) {
      return position;
    }
    if (worldPosition case final worldPosition?) {
      return await connection.getWorldCanvasPosition(
        worldPosition,
        camera: camera,
      );
    }
    return await connection.getComponentCanvasPosition(
      component!,
      anchor: anchor,
    );
  }

  /// Describes the target, which is at the [resolved] canvas position, for
  /// the output of a command.
  String describe(Vector2 resolved) {
    final at =
        '${formatCoordinate(resolved.x)},${formatCoordinate(resolved.y)}';
    if (worldPosition case final worldPosition?) {
      return 'world position ${formatCoordinate(worldPosition.x)},'
          '${formatCoordinate(worldPosition.y)} at $at';
    }
    return component == null ? at : 'component $component at $at';
  }

  static bool _isAnchor(String value) {
    if (RegExp(r'^[a-zA-Z]+$').hasMatch(value)) {
      return true;
    }
    final parts = value.split(',').map(double.tryParse).toList();
    return parts.length == 2 && parts.every((p) => p != null && p.isFinite);
  }
}

/// Formats a canvas coordinate with at most two decimals.
String formatCoordinate(double value) {
  final fixed = value.toStringAsFixed(2);
  return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
}

Map<String, double> _positionJson(Vector2 position) {
  return {'x': position.x, 'y': position.y};
}

/// Parses the [value] of the [option], which has to be a number above zero.
double positiveNumber(Command<int> command, String option, String value) {
  final number = double.tryParse(value);
  if (number == null || !number.isFinite || number <= 0) {
    throw UsageException(
      '--$option has to be a positive number, got $value.',
      command.usage,
    );
  }
  return number;
}

/// Parses a position given as `x,y`.
Vector2 parsePosition(Command<int> command, String value) {
  final parts = value.split(',').map(double.tryParse).toList();
  if (parts.length != 2 || parts.any((p) => p == null || !p.isFinite)) {
    throw UsageException(
      'A position has to be two numbers separated by a comma, got $value.',
      command.usage,
    );
  }
  return (x: parts[0]!, y: parts[1]!);
}
