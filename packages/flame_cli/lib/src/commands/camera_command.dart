import 'package:args/command_runner.dart';
import 'package:flame_cli/src/command_categories.dart';
import 'package:flame_cli/src/commands/flame_command.dart';
import 'package:flame_cli/src/commands/input_commands.dart';
import 'package:flame_cli/src/flame_connection.dart';
import 'package:flame_cli/src/game_responses.dart';
import 'package:flame_cli/src/positional_arguments.dart';
import 'package:io/io.dart';

/// Shows or changes which part of the world a camera shows.
class CameraCommand(super.out, super.workingDirectory)
    extends FlameCommand
    implements SuggestsArguments {
  this {
    argParser
      ..addOption(
        'position',
        help: 'Move the camera to this position in the world, as x,y.',
      )
      ..addOption(
        'component',
        abbr: 'c',
        help:
            'Move the camera to a component: its id, from the tree command, or '
            'the name of its ComponentKey.',
      )
      ..addOption(
        'anchor',
        abbr: 'a',
        help:
            'The point of the component to move to, as a name like center or '
            'topLeft, or as x,y between 0 and 1.',
        defaultsTo: 'center',
      )
      ..addOption(
        'follow',
        abbr: 'f',
        help:
            'Move the camera to the position of a component and keep following '
            'it: its id, from the tree command, or the name of its '
            'ComponentKey.',
      )
      ..addFlag(
        'stop-following',
        negatable: false,
        help: 'Stop following a component, and leave the camera where it is.',
      )
      ..addOption(
        'zoom',
        abbr: 'z',
        help: 'The zoom level, where 2 shows everything twice as large as 1.',
      )
      ..addOption(
        'camera',
        help:
            'The id or the name of the ComponentKey of the camera. By default '
            'this is the camera of the game, or the one that shows the world '
            'of the component.',
      );
  }

  @override
  String get name => 'camera';

  @override
  String get category => CommandCategories.changing;

  @override
  String get description =>
      'Show the position and the zoom of the camera, change them, or make it '
      'follow a component. Moving the camera makes it stop following.';

  @override
  String get invocation =>
      'flame camera\n'
      '       flame camera [--position <x,y>] [--zoom <zoom>]\n'
      '       flame camera --component <id or key> [--anchor <anchor>] '
      '[--zoom <zoom>]\n'
      '       flame camera --follow <id or key> [--zoom <zoom>]\n'
      '       flame camera --stop-following [--zoom <zoom>]';

  @override
  String? suggestionFor(String argument) {
    if (argument.contains(',')) {
      return '--position $argument';
    }
    return double.tryParse(argument) == null ? null : '--zoom $argument';
  }

  Vector2? _position;
  ComponentReference? _component;
  ComponentReference? _follow;
  bool _stopFollowing = false;
  String? _anchor;
  double? _zoom;

  @override
  void validate() {
    final arguments = argResults!;
    final position = arguments.option('position');
    final component = arguments.option('component');
    final follow = arguments.option('follow');
    _stopFollowing = arguments.flag('stop-following');
    final moves = [
      if (position != null) '--position',
      if (component != null) '--component',
      if (follow != null) '--follow',
      if (_stopFollowing) '--stop-following',
    ];
    if (moves.length > 1) {
      throw UsageException(
        'Pass either ${moves[0]} or ${moves[1]}, not both.',
        usage,
      );
    }
    if (follow != null && arguments.wasParsed('anchor')) {
      throw UsageException(
        '--anchor can only be used with --component. With --follow the camera '
        'follows the position of the component, which is at its own anchor.',
        usage,
      );
    }
    _position = position == null ? null : parsePosition(this, position);
    _component = component == null ? null : ComponentReference.parse(component);
    _follow = follow == null ? null : ComponentReference.parse(follow);
    _anchor = anchorOption(this, 'anchor', component);
    final zoom = arguments.option('zoom');
    _zoom = zoom == null ? null : positiveNumber(this, 'zoom', zoom);
  }

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    final camera = argResults!.option('camera');
    final CameraInfo info;
    if (_follow case final component?) {
      info = await connection.followComponent(
        component,
        camera: camera,
        zoom: _zoom,
      );
    } else if (_stopFollowing) {
      info = await connection.stopFollowing(camera: camera, zoom: _zoom);
    } else if ((_position ?? _component ?? _zoom) != null) {
      info = await connection.setCamera(
        camera: camera,
        position: _position,
        component: _component,
        anchor: _anchor,
        zoom: _zoom,
      );
    } else {
      info = await connection.getCamera(camera: camera);
    }
    writeResult(
      info.toJson(),
      formatCameraInfo(info, wasMoved: !_stopFollowing),
    );
    return ExitCode.success.code;
  }
}

/// Formats what a camera shows with one line per field.
///
/// If the camera stopped following a component, [wasMoved] tells whether that
/// is because it was moved, instead of being what was asked for.
String formatCameraInfo(CameraInfo info, {bool wasMoved = true}) {
  String format(double x, double y) =>
      '${formatCoordinate(x)},${formatCoordinate(y)}';

  final CameraInfo(:position, visibleWorldRect: visible) = info;
  final visiblePosition = format(visible.x, visible.y);
  final visibleSize = format(visible.width, visible.height);
  return [
    'camera: ${info.name}',
    'id: ${info.id}',
    'position: ${format(position.x, position.y)}',
    'zoom: ${info.zoom}',
    'angle: ${info.angle}',
    'visible world: $visiblePosition size $visibleSize',
    if (info.stoppedFollowing)
      'following: no longer${wasMoved ? ', since the camera was moved' : ''}'
    else
      'following: ${info.isFollowing ? 'yes' : 'no'}',
  ].join('\n');
}
