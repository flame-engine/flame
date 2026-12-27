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
      'Show the position and the zoom of the camera, or change them. Moving '
      'the camera makes it stop following a component.';

  @override
  String get invocation =>
      'flame camera\n'
      '       flame camera [--position <x,y>] [--zoom <zoom>]\n'
      '       flame camera --component <id or key> [--anchor <anchor>] '
      '[--zoom <zoom>]';

  @override
  String? suggestionFor(String argument) {
    if (argument.contains(',')) {
      return '--position $argument';
    }
    return double.tryParse(argument) == null ? null : '--zoom $argument';
  }

  Vector2? _position;
  ComponentReference? _component;
  String? _anchor;
  double? _zoom;

  @override
  void validate() {
    final arguments = argResults!;
    final position = arguments.option('position');
    final component = arguments.option('component');
    if (position != null && component != null) {
      throw UsageException(
        'Pass either --position or --component, not both.',
        usage,
      );
    }
    _position = position == null ? null : parsePosition(this, position);
    _component = component == null ? null : ComponentReference.parse(component);
    _anchor = anchorOption(this, 'anchor', component);
    final zoom = arguments.option('zoom');
    if (zoom != null) {
      _zoom = positiveNumber(this, 'zoom', zoom);
    }
  }

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    final camera = argResults!.option('camera');
    final isChange = (_position ?? _component ?? _zoom) != null;
    final info = isChange
        ? await connection.setCamera(
            camera: camera,
            position: _position,
            component: _component,
            anchor: _anchor,
            zoom: _zoom,
          )
        : await connection.getCamera(camera: camera);
    writeResult(info.toJson(), formatCameraInfo(info));
    return ExitCode.success.code;
  }
}

/// Formats what a camera shows with one line per field.
String formatCameraInfo(CameraInfo info) {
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
      'following: no longer, since the camera was moved'
    else
      'following: ${info.isFollowing ? 'yes' : 'no'}',
  ].join('\n');
}
