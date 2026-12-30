import 'package:args/command_runner.dart';
import 'package:flame_cli/src/command_categories.dart';
import 'package:flame_cli/src/commands/flame_command.dart';
import 'package:flame_cli/src/commands/inspect_command.dart';
import 'package:flame_cli/src/component_properties.dart';
import 'package:flame_cli/src/flame_connection.dart';
import 'package:flame_cli/src/game_responses.dart';
import 'package:flame_cli/src/positional_arguments.dart';
import 'package:io/io.dart';

/// Changes the attributes of a component.
class SetCommand(super.out, super.workingDirectory)
    extends FlameCommand
    implements TakesPositionalArguments {
  this {
    argParser
      ..addOption(
        'position',
        help: 'The position of the component, as x,y.',
      )
      ..addOption(
        'size',
        help: 'The size of the component, as width,height.',
      )
      ..addOption(
        'angle',
        help: 'The angle of the component, in radians.',
      )
      ..addOption(
        'scale',
        help: 'The scale of the component, as x,y or a single number.',
      )
      ..addOption(
        'anchor',
        help:
            'The anchor of the component, for example center, topLeft or '
            'bottomRight, or as x,y between 0 and 1.',
      )
      ..addOption(
        'priority',
        help: 'The render priority of the component.',
      )
      ..addMultiOption(
        'property',
        abbr: 'p',
        splitCommas: false,
        valueHelp: 'name=value',
        help:
            'A property that the game has registered, as printed by the '
            'inspect command, for example "health=5". If several sections '
            'have a property with this name, put the title of the section in '
            'front, like "Player/health=5". Can be given several times.',
      )
      ..addMultiOption(
        'property-null',
        splitCommas: false,
        valueHelp: 'name',
        help: 'A property to set to null. Can be given several times.',
      );
  }

  @override
  String get name => 'set';

  @override
  String get category => CommandCategories.changing;

  @override
  String get description =>
      'Change the position, size, angle, scale, anchor or priority of a '
      'component, or the properties that the game has registered for it.';

  @override
  String get invocation => 'flame set <component id> [options]';

  late int _id;
  late Map<String, String> _values;
  late List<String> _properties;
  late List<String> _nullProperties;

  @override
  void validate() {
    _id = componentIdArgument(this);
    _values = {
      ...?_vector('position', 'x', 'y'),
      ...?_vector('size', 'width', 'height'),
      ...?_number('angle'),
      ...?_vector('scale', 'scaleX', 'scaleY', allowSingle: true),
      ...?_anchor(),
      ...?_number('priority', integer: true),
    };
    _properties = argResults!.multiOption('property');
    _nullProperties = argResults!.multiOption('property-null');
    for (final property in _properties) {
      if (property.indexOf('=') < 1) {
        throw UsageException(
          '--property has to be a name and a value, for example "health=5", '
          'got "$property".',
          usage,
        );
      }
    }
    if (_values.isEmpty && _properties.isEmpty && _nullProperties.isEmpty) {
      throw UsageException('Pass at least one attribute to change.', usage);
    }
  }

  @override
  Future<int> runWithConnection(FlameConnection connection) async {
    // All the properties are looked up first, so that nothing is changed if one
    // of them doesn't exist.
    final hasProperties = _properties.isNotEmpty || _nullProperties.isNotEmpty;
    final sections = hasProperties
        ? await connection.getComponentSections(_id)
        : const <ComponentSection>[];
    final changes = [
      for (final assignment in _properties)
        parseAssignment(sections, assignment),
      for (final reference in _nullProperties)
        parseNullAssignment(sections, reference),
    ];

    for (final MapEntry(:key, :value) in _values.entries) {
      await connection.setPositionComponentAttribute(_id, key, value);
    }
    for (final (:property, :value) in changes) {
      await connection.setComponentProperty(_id, property, value);
    }
    await writeComponentInfo(this, connection, _id);
    return ExitCode.success.code;
  }

  Map<String, String>? _number(String option, {bool integer = false}) {
    final value = argResults!.option(option);
    if (value == null) {
      return null;
    }
    final parsed = integer ? int.tryParse(value) : double.tryParse(value);
    if (parsed == null) {
      throw UsageException('--$option has to be a number, got $value.', usage);
    }
    return {option: parsed.toString()};
  }

  Map<String, String>? _vector(
    String option,
    String xAttribute,
    String yAttribute, {
    bool allowSingle = false,
  }) {
    final value = argResults!.option(option);
    if (value == null) {
      return null;
    }
    final parts = value.split(',').map(double.tryParse).toList();
    if (parts.length == 1 && allowSingle && parts.single != null) {
      parts.add(parts.single);
    }
    if (parts.length != 2 || parts.contains(null)) {
      throw UsageException(
        '--$option has to be two numbers separated by a comma, got $value.',
        usage,
      );
    }
    return {
      xAttribute: parts[0].toString(),
      yAttribute: parts[1].toString(),
    };
  }

  Map<String, String>? _anchor() {
    final value = argResults!.option('anchor');
    if (value == null) {
      return null;
    }
    if (RegExp(r'^[a-zA-Z]+$').hasMatch(value)) {
      return {'anchor': value};
    }
    final parts = value.split(',').map(double.tryParse).toList();
    if (parts.length != 2 || parts.contains(null)) {
      throw UsageException(
        '--anchor has to be a name like center, or two numbers separated by '
        'a comma, got $value.',
        usage,
      );
    }
    return {'anchor': 'Anchor(${parts[0]}, ${parts[1]})'};
  }
}
