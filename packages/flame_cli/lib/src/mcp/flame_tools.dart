import 'package:dart_mcp/server.dart';

/// A command of the CLI that the MCP server offers as a tool.
///
/// The arguments of the tool are translated to the arguments of the command
/// by [toCommandLine], so the validation and the behavior of the two are the
/// same.
class const CommandTool({
  required final String name,
  required final String description,

  /// The command and its subcommands, such as `['input', 'tap']`.
  required final List<String> command,

  /// The arguments of the tool. All but the [subcommand] and the
  /// [positionals] are options of the command, with the name in camel case.
  final Map<String, Schema> properties = const {},
  final List<String> required = const [],

  /// The argument that selects the subcommand, if any.
  final String? subcommand,

  /// The arguments that are passed by position instead of as an option, in
  /// order.
  final List<String> positionals = const [],

  /// Whether the tool neither changes the game nor writes any files.
  final bool readOnly = false,

  /// Whether the command is called with `--json`.
  final bool json = true,

  /// The field in the result of the command that holds the path of the image
  /// that it wrote to its `--output`. The image is then part of the result.
  final String? imagePathField,

  /// The exit codes, other than 0, with which the command still reports a
  /// result instead of an error.
  final Set<int> resultExitCodes = const {},
}) {
  /// The description of the tool for the MCP client.
  Tool toTool() {
    return Tool(
      name: name,
      description: description,
      inputSchema: ObjectSchema(
        properties: properties,
        required: required,
        additionalProperties: false,
      ),
      annotations: ToolAnnotations(
        readOnlyHint: readOnly,
        // Writing an image can replace an existing file.
        destructiveHint: imagePathField != null,
        openWorldHint: false,
      ),
    );
  }

  /// The arguments for the CLI that run this tool with the given [arguments],
  /// which have to match the [properties].
  List<String> toCommandLine(Map<String, Object?> arguments) {
    return [
      ...command,
      if (subcommand != null) _text(arguments[subcommand]),
      for (final MapEntry(:key, :value) in arguments.entries)
        if (key != subcommand && !positionals.contains(key))
          ...switch (value) {
            true => ['--${optionName(key)}'],
            false => const <String>[],
            final List<Object?> values => [
              for (final value in values) ..._option(key, '$value'),
            ],
            _ => _option(key, _text(value)),
          },
      if (json) '--json',
      // Keeps values that start with a dash, such as the position -10,20,
      // from being read as options.
      '--',
      for (final positional in positionals)
        if (arguments[positional] case final value?) _text(value),
    ];
  }

  /// The arguments that pass [value] to the option for [argument].
  ///
  /// The parser of the command line only accepts a value with several lines
  /// when it is an argument of its own.
  static List<String> _option(String argument, String value) {
    final option = '--${optionName(argument)}';
    return value.contains(RegExp(r'[\r\n]'))
        ? [option, value]
        : ['$option=$value'];
  }

  /// The name of the command line option for the camel case [argument].
  static String optionName(String argument) {
    return argument.replaceAllMapped(
      RegExp('[A-Z]'),
      (match) => '-${match[0]!.toLowerCase()}',
    );
  }

  /// JSON does not distinguish 5 from 5.0, but the integer options do.
  static String _text(Object? value) {
    return switch (value) {
      final double number when number == number.truncateToDouble() =>
        number.toInt().toString(),
      _ => '$value',
    };
  }
}

final _uri = {
  'uri': StringSchema(
    description:
        'The Dart VM Service URI of the game. Only needed when the game was '
        'not started with flame run.',
  ),
};

final _instance = {
  'instance': StringSchema(
    description:
        'The name of the running instance of the project, from status. Only '
        'needed when the project was started several times, for example on '
        'several devices, and it is not the one started last. This is not '
        'one of the games within an app.',
  ),
};

final _game = {
  'game': StringSchema(
    description:
        'The id or the type of the game in the app, from the games tool. Only '
        'needed when the app has several games and it is not the current one.',
  ),
};

/// The arguments that choose which game a tool is for.
final _target = {..._uri, ..._instance, ..._game};

/// The arguments that choose the `flame run` that a tool is for.
final _run = {
  ..._instance,
  'port': IntegerSchema(
    description:
        'The control port of the flame run to address, as shown by status. '
        'Only needed when it is not the one started last.',
  ),
};

final _componentId = IntegerSchema(
  description: 'The id of the component, from the tree tool.',
);

final _waitOptions = {
  'timeout': NumberSchema(
    description:
        'The number of seconds to wait, 10 by default. With 0 the condition '
        'is checked once.',
  ),
  'interval': NumberSchema(
    description: 'The number of seconds between two checks, 0.2 by default.',
  ),
  ..._target,
};

/// The arguments that choose widgets of the app.
final _widgetQuery = {
  'text': StringSchema(
    description:
        'The text or the label of the widget, without regard to case. A part '
        'of it is enough when no widget has exactly this text.',
  ),
  'key': StringSchema(description: 'The value of the ValueKey of the widget.'),
  'type': StringSchema(
    description:
        'The type of the widget, for example FilledButton. With text, the '
        'text can also be somewhere within the widget.',
  ),
  'id': IntegerSchema(
    description: 'The id of the widget, from the widgets tool.',
  ),
  'exact': BooleanSchema(description: 'Only match the text as a whole.'),
};

final _widgetIndex = IntegerSchema(
  description:
      'Which one of the matching widgets to use, counted from 0 in the order '
      'of the widgets tool.',
  minimum: 0,
);

StringSchema _componentReference(String usage) {
  return StringSchema(
    description:
        '$usage, given as its id from the tree tool or as the name of its '
        'ComponentKey.',
  );
}

StringSchema _anchor(String component) {
  return StringSchema(
    description:
        'The point within $component, as a name like center or topLeft, or '
        'as "x,y" between 0 and 1. The default is center.',
  );
}

/// The arguments of the input tools for pointers.
final _pointer = {
  'world': BooleanSchema(
    description:
        'The positions are in the coordinates of the world instead of the '
        'canvas. They have to be visible through the camera.',
  ),
  'camera': _camera(
    'With world, the camera that shows the world, instead of the camera of '
    'the game',
  ),
  'hitTest': BooleanSchema(
    description:
        'Fail without sending the input if a Flutter widget on top of the '
        'game, such as a dialog, would receive it on a real device. Without '
        'this the input is sent anyway, and blockedBy in the result is that '
        'widget.',
  ),
};

/// The arguments for how a gesture is spread over time.
final _timing = {
  'duration': NumberSchema(
    description:
        'The number of seconds that the gesture takes, for example 0.5. It '
        'then ends with the velocity that it had. By default all the events '
        'are sent at once and the velocity is zero.',
  ),
  'steps': IntegerSchema(
    description:
        'The number of updates between the start and the end. The default is '
        '10, or 60 per second with duration.',
  ),
};

/// The arguments of the input tools for a single point.
final _point = {
  'position': StringSchema(
    description: 'The position as "x,y" in canvas coordinates.',
  ),
  'component': _componentReference('The component to use instead'),
  'anchor': _anchor('the component'),
  ..._pointer,
};

StringSchema _camera(String usage) {
  return StringSchema(
    description:
        '$usage, given as its id from the tree tool or as the name of its '
        'ComponentKey.',
  );
}

/// The commands that the MCP server offers as tools, in the order in which
/// they are listed.
///
/// `create` and `devtools` are left out, since the server belongs to a project
/// that already exists and an agent cannot use the DevTools.
final List<CommandTool> commandTools = [
  CommandTool(
    name: 'status',
    description:
        'Show whether the game is running and reachable, and whether it is '
        'paused, and list all the running instances of the project with their '
        'name and device.',
    command: const ['status'],
    properties: {..._uri, ..._run},
    readOnly: true,
    resultExitCodes: const {69},
  ),
  CommandTool(
    name: 'reload',
    description:
        'Hot reload the game after changing the code. The result has the '
        'compile errors when it fails.',
    command: const ['reload'],
    properties: {
      'merge': BooleanSchema(
        description:
            'Also apply the changes to constructors and onLoad methods to '
            'the live components, keeping their state.',
      ),
      'keepRuntime': BooleanSchema(
        description:
            'With merge, keep the values that changed while the game was '
            'running when the code changed them too.',
      ),
      'uri': StringSchema(
        description:
            'With merge, the Dart VM Service URI of the game. Only needed '
            'when the game was not started with flame run.',
      ),
      'game': StringSchema(
        description:
            'With merge, the id or the type of the game in the app, from the '
            'games tool. Only needed when it is not the current one.',
      ),
      ..._run,
    },
  ),
  CommandTool(
    name: 'restart',
    description: 'Hot restart the game, which resets its state.',
    command: const ['restart'],
    properties: _run,
  ),
  CommandTool(
    name: 'stop',
    description: 'Stop the game and wait until it has exited.',
    command: const ['stop'],
    properties: _run,
  ),
  CommandTool(
    name: 'logs',
    description:
        'Get the last lines of the output of the game, including exceptions. '
        'The log is kept after the game has stopped.',
    command: const ['logs'],
    properties: {
      'lines': IntegerSchema(
        description: 'The number of lines, 100 by default.',
        minimum: 0,
      ),
      'instance': StringSchema(
        description:
            'The name of an instance of the project, which is the one started '
            'last by default. It does not have to be running anymore.',
      ),
    },
    readOnly: true,
  ),
  CommandTool(
    name: 'games',
    description:
        'List the games of the app, for the game argument of the other tools. '
        'An app can have several, and the current one is used by default.',
    command: const ['games'],
    properties: {..._uri, ..._instance},
    readOnly: true,
  ),
  CommandTool(
    name: 'snapshot',
    description:
        'See the game: render it, the world or a single component, and '
        'return the image. The pixels of an image of the whole game divided '
        'by the pixelRatio in the result are the coordinates for the input '
        'tools.',
    command: const ['snapshot'],
    properties: {
      'component': IntegerSchema(
        description: 'The id of a single component to render.',
      ),
      'app': BooleanSchema(
        description:
            'Render the whole app instead of only the game, with the Flutter '
            'widgets around and on top of it, such as overlays and dialogs. '
            'Its coordinates are the ones for widget_tap.',
      ),
      'world': BooleanSchema(
        description:
            'Render the whole world instead of what the camera shows, '
            'including what is off screen.',
      ),
      'rect': StringSchema(
        description:
            'Render this part of the world, as "x,y,width,height" in world '
            'coordinates.',
      ),
      'annotate': BooleanSchema(
        description:
            'Draw the box, id and type of every visible component on the '
            'image, and list the boxes in the result.',
      ),
      'filter': StringSchema(
        description:
            'With annotate, a case insensitive regular expression for the '
            'types of the components to annotate.',
      ),
      'maxSize': IntegerSchema(
        description:
            'The maximum length in pixels of the longest side of the image, '
            'which is scaled down to fit.',
      ),
      'pixelRatio': NumberSchema(
        description: 'The pixel ratio to render with, 1 by default.',
      ),
      'output': StringSchema(
        description:
            'A file to also write the PNG image to, relative to the project, '
            'for example to compare it with the diff tool later.',
      ),
      ..._target,
    },
    imagePathField: 'path',
  ),
  CommandTool(
    name: 'tree',
    description:
        'Get the component tree of the game, with the id and the attributes '
        'of every component.',
    command: const ['tree'],
    properties: {
      'filter': StringSchema(
        description:
            'A case insensitive regular expression for the types of the '
            'components to show, together with their ancestors and children.',
      ),
      'depth': IntegerSchema(
        description: 'The number of levels below the game to show.',
        minimum: 0,
      ),
      ..._target,
    },
    readOnly: true,
    // The text holds the same information in a fraction of the size.
    json: false,
  ),
  CommandTool(
    name: 'inspect',
    description:
        'Get the details of a component, and in sections the properties that '
        'the game has registered for it, such as its health or speed.',
    command: const ['inspect'],
    properties: {'id': _componentId, ..._target},
    required: const ['id'],
    positionals: const ['id'],
    readOnly: true,
  ),
  CommandTool(
    name: 'widgets',
    description:
        'List the Flutter widgets that the app shows around and on top of the '
        'game: its texts, buttons and text fields, with their position and '
        'size, or the widgets that match the arguments. Also works before a '
        'game is shown, for example on a login screen.',
    command: const ['widgets'],
    properties: {
      ..._widgetQuery,
      'offScreen': BooleanSchema(
        description: 'Also list the widgets that are scrolled out of view.',
      ),
      ..._uri,
      ..._instance,
    },
    readOnly: true,
    // The text holds the same information in a fraction of the size.
    json: false,
  ),
  CommandTool(
    name: 'eval',
    description:
        'Evaluate a Dart expression in the running app and return the result. '
        'The current game is available as game. await is not supported.',
    command: const ['eval'],
    properties: {
      'expression': StringSchema(
        description: 'The expression, for example "game.world.children.length"',
      ),
      'library': StringSchema(
        description:
            'The URI of the library whose names the expression can use, for '
            'example package:my_game/player.dart. By default that is the one '
            'with the main function.',
      ),
      ..._target,
    },
    required: const ['expression'],
    positionals: const ['expression'],
  ),
  CommandTool(
    name: 'wait_component',
    description:
        'Wait until a component exists, until a number of them exist, or '
        'until none of them exist. Pass the type or the id. It is an error '
        'when the timeout is reached first.',
    command: const ['wait', 'component'],
    properties: {
      'type': StringSchema(
        description:
            'A case insensitive regular expression for the type of the '
            'components.',
      ),
      'id': _componentId,
      'where': ListSchema(
        description:
            'Conditions on the attributes position.x, position.y, size.x, '
            'size.y, scale.x, scale.y, angle and priority, for example '
            '"position.x > 100", or on the properties of the game from the '
            'inspect tool, for example "health <= 0", "Player/velocity.x > 0" '
            'or "state == running". All of them have to hold.',
        items: StringSchema(),
      ),
      'count': IntegerSchema(
        description: 'Wait until exactly this number of components match.',
      ),
      'atLeast': IntegerSchema(
        description: 'Wait until at least this number of components match.',
      ),
      'gone': BooleanSchema(description: 'Wait until no components match.'),
      ..._waitOptions,
    },
    positionals: const ['type'],
    readOnly: true,
  ),
  CommandTool(
    name: 'wait_overlay',
    description:
        'Wait until an overlay is shown or hidden. It is an error when the '
        'timeout is reached first.',
    command: const ['wait', 'overlay'],
    properties: {
      'overlay': StringSchema(description: 'The name of the overlay.'),
      'hidden': BooleanSchema(
        description: 'Wait until it is hidden instead of shown.',
      ),
      ..._waitOptions,
    },
    required: const ['overlay'],
    positionals: const ['overlay'],
    readOnly: true,
  ),
  CommandTool(
    name: 'wait_widget',
    description:
        'Wait until a visible Flutter widget exists, until a number of them '
        'exist, or until none of them exist. Pass the text, key, type or id. '
        'It is an error when the timeout is reached first.',
    command: const ['wait', 'widget'],
    properties: {
      ..._widgetQuery,
      'count': IntegerSchema(
        description: 'Wait until exactly this number of widgets match.',
      ),
      'atLeast': IntegerSchema(
        description: 'Wait until at least this number of widgets match.',
      ),
      'gone': BooleanSchema(description: 'Wait until no widgets match.'),
      ...{..._waitOptions}..remove('game'),
    },
    readOnly: true,
  ),
  CommandTool(
    name: 'wait_state',
    description:
        'Wait until the game loop is paused or resumed. It is an error when '
        'the timeout is reached first.',
    command: const ['wait'],
    properties: {
      'state': UntitledSingleSelectEnumSchema(
        description: 'The state to wait for.',
        values: const ['paused', 'resumed'],
      ),
      ..._waitOptions,
    },
    required: const ['state'],
    subcommand: 'state',
    readOnly: true,
  ),
  CommandTool(
    name: 'diff',
    description:
        'Compare two PNG files of the same size, for example two snapshots. '
        'Returns how much and where they differ, and an image with the '
        'differing pixels in red.',
    command: const ['diff'],
    properties: {
      'before': StringSchema(
        description: 'The first file, relative to the project.',
      ),
      'after': StringSchema(
        description: 'The second file, relative to the project.',
      ),
      'threshold': IntegerSchema(
        description:
            'How much a color channel may differ before a pixel counts as '
            'different, from 0 to 255. The default is 0.',
      ),
      'output': StringSchema(
        description:
            'A file to also write the image of the differences to, relative '
            'to the project.',
      ),
    },
    required: const ['before', 'after'],
    positionals: const ['before', 'after'],
    imagePathField: 'output',
  ),
  CommandTool(
    name: 'set',
    description:
        'Change the attributes of a component, or the properties that the game '
        'has registered for it.',
    command: const ['set'],
    properties: {
      'id': _componentId,
      'position': StringSchema(description: 'The position, as "x,y".'),
      'size': StringSchema(description: 'The size, as "width,height".'),
      'angle': NumberSchema(description: 'The angle in radians.'),
      'scale': StringSchema(
        description: 'The scale, as "x,y" or a single number.',
      ),
      'anchor': StringSchema(
        description:
            'The anchor, as a name like center or topLeft, or as "x,y" '
            'between 0 and 1.',
      ),
      'priority': IntegerSchema(description: 'The render priority.'),
      'property': ListSchema(
        description:
            'Properties from the sections of the inspect tool to change, as '
            '"name=value", for example "health=5". If the name is not unique, '
            'put the title of the section in front, like "Player/health=5". A '
            'vector is set with "velocity=10,20".',
        items: StringSchema(),
      ),
      'propertyNull': ListSchema(
        description: 'The names of properties to set to null.',
        items: StringSchema(),
      ),
      ..._target,
    },
    required: const ['id'],
    positionals: const ['id'],
  ),
  CommandTool(
    name: 'camera',
    description:
        'Show the position and the zoom of the camera, or change them when '
        'any of these are passed. Moving the camera makes it stop following '
        'a component.',
    command: const ['camera'],
    properties: {
      'position': StringSchema(
        description: 'Move to this position in the world, as "x,y".',
      ),
      'component': _componentReference('Move to this component'),
      'anchor': _anchor('the component'),
      'zoom': NumberSchema(
        description:
            'The zoom level, where 2 shows everything twice as large as 1.',
      ),
      'camera': _camera(
        'The camera, instead of the one of the game or the one that shows '
        'the world of the component',
      ),
      ..._target,
    },
  ),
  CommandTool(
    name: 'pause',
    description:
        'Pause the game loop, so that snapshots are stable and the game can '
        'be stepped.',
    command: const ['pause'],
    properties: _target,
  ),
  CommandTool(
    name: 'resume',
    description: 'Resume the game loop after it was paused.',
    command: const ['resume'],
    properties: _target,
  ),
  CommandTool(
    name: 'step',
    description:
        'Advance the game by a number of frames, pausing it first if it is '
        'running.',
    command: const ['step'],
    properties: {
      'frames': IntegerSchema(
        description: 'The number of frames, 1 by default.',
      ),
      'time': NumberSchema(
        description:
            'The time in seconds that passes in each frame, 0.016667 by '
            'default.',
      ),
      ..._target,
    },
  ),
  CommandTool(
    name: 'debug',
    description:
        'Show or change the debug mode, which renders hitboxes, bounds and '
        'other debug information.',
    command: const ['debug'],
    properties: {
      'mode': UntitledSingleSelectEnumSchema(
        description:
            'Turns the debug mode on or off. Leave it out to only read it.',
        values: const ['on', 'off'],
      ),
      'component': IntegerSchema(
        description: 'The id of a single component, instead of the game.',
      ),
      ..._target,
    },
    positionals: const ['mode'],
  ),
  CommandTool(
    name: 'overlays',
    description: 'List the overlays of the game and which of them are shown.',
    command: const ['overlays'],
    properties: _target,
    readOnly: true,
  ),
  CommandTool(
    name: 'overlay',
    description: 'Show or hide an overlay of the game.',
    command: const ['overlay'],
    properties: {
      'action': UntitledSingleSelectEnumSchema(
        description:
            'Show or hide the overlay, or show only this one and hide all '
            'the others.',
        values: const ['show', 'hide', 'only'],
      ),
      'overlay': StringSchema(description: 'The name of the overlay.'),
      ..._target,
    },
    required: const ['action', 'overlay'],
    subcommand: 'action',
    positionals: const ['overlay'],
  ),
  CommandTool(
    name: 'input_tap',
    description: 'Tap the game, either at a position or on a component.',
    command: const ['input', 'tap'],
    properties: {..._point, ..._target},
    positionals: const ['position'],
  ),
  CommandTool(
    name: 'input_drag',
    description:
        'Drag across the game. Both the start and the end are either a '
        'position or a component. Pass a duration to drag like a finger.',
    command: const ['input', 'drag'],
    properties: {
      'from': StringSchema(
        description: 'The start as "x,y" in canvas coordinates.',
      ),
      'to': StringSchema(
        description: 'The end as "x,y" in canvas coordinates.',
      ),
      'fromComponent': _componentReference('The component to start on'),
      'toComponent': _componentReference('The component to end on'),
      'fromAnchor': _anchor('fromComponent'),
      'toAnchor': _anchor('toComponent'),
      ..._timing,
      ..._pointer,
      ..._target,
    },
    positionals: const ['from', 'to'],
  ),
  CommandTool(
    name: 'input_pinch',
    description:
        'Pinch with two fingers around a position or a component, to scale, '
        'rotate and move.',
    command: const ['input', 'pinch'],
    properties: {
      ..._point,
      'scale': NumberSchema(
        description:
            'How much the distance between the fingers changes. More than 1 '
            'moves them apart, which usually zooms in.',
      ),
      'rotation': NumberSchema(
        description: 'How much the fingers rotate, in radians.',
      ),
      'move': StringSchema(
        description:
            'How much the point between the fingers moves on the canvas, as '
            '"x,y".',
      ),
      ..._timing,
      ..._target,
    },
    positionals: const ['position'],
  ),
  CommandTool(
    name: 'input_scroll',
    description:
        'Scroll at a position or on a component, like with a mouse wheel.',
    command: const ['input', 'scroll'],
    properties: {
      ..._point,
      'by': StringSchema(
        description:
            'How much to scroll, as "x,y" in logical pixels, where positive '
            'numbers scroll to the right and down.',
      ),
      ..._target,
    },
    required: const ['by'],
    positionals: const ['position'],
  ),
  CommandTool(
    name: 'input_key',
    description:
        'Press and release a key. To hold it, send it with down, and with up '
        'later.',
    command: const ['input', 'key'],
    properties: {
      'key': StringSchema(
        description: 'The key, such as space, enter, arrowLeft or a.',
      ),
      'down': BooleanSchema(
        description: 'Only press the key down, without releasing it.',
      ),
      'up': BooleanSchema(description: 'Only release the key.'),
      ..._target,
    },
    required: const ['key'],
    positionals: const ['key'],
  ),
  CommandTool(
    name: 'widget_tap',
    description:
        'Tap a Flutter widget of the app, such as a button of a menu or a '
        'dialog, or a position in the app. The widget is scrolled into view '
        'if needed.',
    command: const ['widget', 'tap'],
    properties: {
      'position': StringSchema(
        description:
            'The position as "x,y" in the coordinates of the app, instead of '
            'a widget.',
      ),
      ..._widgetQuery,
      'index': _widgetIndex,
      ..._uri,
      ..._instance,
    },
    positionals: const ['position'],
  ),
  CommandTool(
    name: 'widget_enter',
    description:
        'Replace the content of a text field of the app, which is the focused '
        'one unless another one is chosen.',
    command: const ['widget', 'enter'],
    properties: {
      'text': StringSchema(description: 'The text to enter.'),
      'label': StringSchema(
        description:
            'The label, hint or placeholder of the field, without regard to '
            'case.',
      ),
      'key': StringSchema(
        description: 'The value of the ValueKey of the field.',
      ),
      'id': IntegerSchema(
        description: 'The id of the field, from the widgets tool.',
      ),
      'index': _widgetIndex,
      'exact': BooleanSchema(description: 'Only match the label as a whole.'),
      'submit': BooleanSchema(
        description:
            'Press the action button of the keyboard afterwards, which '
            'submits the field.',
      ),
      ..._uri,
      ..._instance,
    },
    required: const ['text'],
    positionals: const ['text'],
  ),
];
