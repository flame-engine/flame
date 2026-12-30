import 'package:args/command_runner.dart';
import 'package:flame_cli/src/command_categories.dart';
import 'package:flame_cli/src/commands/flame_command.dart';
import 'package:flame_cli/src/flame_connection.dart';
import 'package:flame_cli/src/game_responses.dart';
import 'package:flame_cli/src/json_output.dart';
import 'package:flame_cli/src/positional_arguments.dart';
import 'package:io/io.dart';

/// Prints information about a single component.
class InspectCommand(super.out, super.workingDirectory)
    extends FlameCommand
    implements TakesPositionalArguments {
  @override
  String get name => 'inspect';

  @override
  String get category => CommandCategories.observing;

  @override
  String get description =>
      'Print the type, key, attributes and other details of a component.';

  @override
  String get invocation => 'flame inspect <component id or key>';

  late ComponentReference _component;

  @override
  void validate() {
    _component = componentArgument(this);
  }

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    writeComponentInfo(this, await connection.getComponentInfo(_component));
    return ExitCode.success.code;
  }
}

/// Prints the details of a component as the result of [command].
void writeComponentInfo(FlameCommand command, ComponentInfo info) {
  if (command.jsonOutput) {
    command.out.writeln(toJsonOutput(info.toJson()));
  } else {
    command.out.write(formatComponentInfo(info));
  }
}

/// Reads the single argument of a command that is the id or the key of a
/// component.
ComponentReference componentArgument(Command<int> command) {
  final rest = command.argResults!.rest;
  if (rest.length != 1) {
    throw UsageException(
      'Pass the id or the key of one component, use the tree command to list '
      'them.',
      command.usage,
    );
  }
  return ComponentReference.parse(rest.single);
}

/// Reads the [option] of a command that holds the id or the key of a
/// component.
///
/// Returns null when the option is not given.
ComponentReference? componentOption(Command<int> command, String option) {
  final value = command.argResults!.option(option);
  return value == null ? null : ComponentReference.parse(value);
}

/// Formats the details of a component with one line per field.
String formatComponentInfo(ComponentInfo info) {
  final attributes = info.attributes;
  final buffer = StringBuffer()
    ..writeln('type: ${info.name}')
    ..writeln('id: ${info.id}');
  if (info.key case final key?) {
    buffer.writeln('key: $key');
  }
  buffer
    ..writeln('parent: ${info.parent ?? 'none'}')
    ..writeln('children: ${info.childCount}')
    ..writeln('debugMode: ${info.debugMode}');
  void writeVector(String name, Vector2? vector) {
    if (vector != null) {
      buffer.writeln('$name: ${vector.x}, ${vector.y}');
    }
  }

  if (attributes.priority case final priority?) {
    buffer.writeln('priority: $priority');
  }
  writeVector('position', attributes.position);
  writeVector('size', attributes.size);
  if (attributes.angle case final angle?) {
    buffer.writeln('angle: $angle');
  }
  writeVector('scale', attributes.scale);
  if (attributes.anchor case final anchor?) {
    buffer.writeln('anchor: $anchor');
  }
  buffer.writeln('toString: ${info.toStringText}');
  return buffer.toString();
}
