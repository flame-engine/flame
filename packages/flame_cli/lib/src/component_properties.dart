import 'dart:convert';
import 'dart:typed_data';

import 'package:flame_cli/src/flame_cli_exception.dart';
import 'package:flame_cli/src/game_responses.dart';
import 'package:io/io.dart';

/// Finds the property that the [reference] stands for in the [sections] of a
/// component, or null if there is none.
///
/// The reference is one of [ComponentProperty.references]. Throws a
/// [FlameCliException] if it stands for several properties.
ComponentProperty? findProperty(
  List<ComponentSection> sections,
  String reference,
) {
  return _single(
    sections,
    reference,
    (property) => property.references.contains(reference),
  );
}

/// A new value for a property of a component, or null to set it to null.
typedef PropertyChange = ({ComponentProperty property, String? value});

/// Finds the property and the value that the [assignment] stands for, which is
/// a reference and a value with a `=` in between.
///
/// The references are compared with the start of the assignment, so that they
/// can have a `=` in them, just like the value.
PropertyChange parseAssignment(
  List<ComponentSection> sections,
  String assignment,
) {
  String? valueFor(ComponentProperty property) {
    for (final reference in property.references) {
      if (assignment.startsWith('$reference=')) {
        return assignment.substring(reference.length + 1);
      }
    }
    return null;
  }

  final reference = assignment.substring(0, assignment.indexOf('='));
  final property =
      _single(sections, reference, (property) => valueFor(property) != null) ??
      _throwNotFound(sections, reference);
  final value = valueFor(property)!;
  if (value == 'null' && property.isNullable && property.type != 'string') {
    throw FlameCliException(
      'Pass --property-null "$reference" to set the property to null.',
      exitCode: ExitCode.data,
    );
  }
  return _change(property, value);
}

/// Finds the property that the [reference] stands for, to set it to null.
PropertyChange parseNullAssignment(
  List<ComponentSection> sections,
  String reference,
) {
  final property =
      findProperty(sections, reference) ?? _throwNotFound(sections, reference);
  if (!property.isNullable) {
    throw FlameCliException(
      'The property $reference cannot be null.',
      exitCode: ExitCode.data,
    );
  }
  return _change(property, null);
}

PropertyChange _change(ComponentProperty property, String? value) {
  if (!property.isEditable) {
    throw FlameCliException(
      'The property ${property.name} is read-only.',
      exitCode: ExitCode.data,
    );
  }
  return (property: property, value: value);
}

ComponentProperty? _single(
  List<ComponentSection> sections,
  String reference,
  bool Function(ComponentProperty property) matches,
) {
  final properties = [for (final section in sections) ...section.properties];
  final found = properties.where(matches).toList();
  if (found.length < 2) {
    return found.firstOrNull;
  }
  throw FlameCliException(
    'The property $reference is ambiguous, use one of these instead: '
    '${_unambiguousReferences(found, properties).join(', ')}',
    exitCode: ExitCode.data,
  );
}

/// The references to the [found] properties that include their section, and
/// that don't stand for any other one of [all] the properties.
Iterable<String> _unambiguousReferences(
  List<ComponentProperty> found,
  List<ComponentProperty> all,
) {
  return found.map((property) {
    return property.references
        .skip(1)
        .firstWhere(
          (reference) =>
              all.where((p) => p.references.contains(reference)).length == 1,
          orElse: () => property.references.last,
        );
  });
}

Never _throwNotFound(List<ComponentSection> sections, String reference) {
  final properties = [for (final section in sections) ...section.properties];
  final available = _unambiguousReferences(properties, properties);
  throw FlameCliException(
    [
      'The component has no property $reference.',
      if (available.isNotEmpty) 'It has ${available.join(', ')}.',
      for (final section in sections)
        if (section.error case final error?)
          'The section ${section.title} could not be read: $error',
    ].join(' '),
    exitCode: ExitCode.data,
  );
}

/// The built-in sections whose values are also attributes of the component.
const _attributeSections = {
  'Priority',
  'Position',
  'Size',
  'Angle',
  'Scale',
  'Anchor',
};

/// Leaves out the [sections] that only repeat the attributes of a component.
List<ComponentSection> withoutAttributes(List<ComponentSection> sections) {
  return [
    for (final section in sections)
      if (!section.isBuiltIn || !_attributeSections.contains(section.title))
        section,
  ];
}

/// Formats the [section] with its title and one line per property.
String formatSection(ComponentSection section) {
  String formatProperty(ComponentProperty property) {
    final suffix = property.isEditable ? '' : ' (read-only)';
    return '  ${property.name}: ${_formatValue(property)}$suffix';
  }

  final title = '${section.title}${section.isBuiltIn ? ' (built-in)' : ''}:';
  if (section.error case final error?) {
    return '$title error: ${_indent(error)}\n';
  }
  return [
    title,
    ...section.properties.map(formatProperty),
    '',
  ].join('\n');
}

String _formatValue(ComponentProperty property) {
  if (property.error case final error?) {
    return 'error: ${_indent(error)}';
  }
  return switch (property.value) {
    [final x, final y] => '$x, $y',
    // The quotes tell an empty string and the text null apart from null.
    final String text when property.type == 'string' => json.encode(text),
    final value => '$value',
  };
}

String _indent(String text) => text.trim().replaceAll('\n', '\n    ');

/// Whether a component fulfills a [PropertyCondition].
///
/// It has a `problem` that says why, if that isn't known because the property
/// could not be read. It `isMissing` if the component doesn't list it.
typedef PropertyResult = ({bool holds, bool isMissing, String? problem});

/// A comparison of a property of a component with a value, as it is given to
/// `--where`, like `Player/health <= 3`.
///
/// The coordinates of a vector are compared with `.x` or `.y` after the name.
class PropertyCondition._(
  /// The reference to the property, including the coordinate if there is one.
  final String reference,
  final String _operator,
  final String _value, {
  required final bool _isQuoted,
}) {
  static final _pattern = RegExp(
    r'^\s*(.+?)\s*(<=|>=|==|!=|<|>)\s*(\S(?:.*\S)?)\s*$',
    dotAll: true,
  );
  static final _quoted = RegExp(r'''^(["'])(.*)\1$''', dotAll: true);

  static PropertyCondition? tryParse(String text) {
    final match = _pattern.firstMatch(text);
    if (match == null) {
      return null;
    }
    final quoted = _quoted.firstMatch(match[3]!);
    final condition = PropertyCondition._(
      match[1]!,
      match[2]!,
      quoted?[2] ?? match[3]!,
      isQuoted: quoted != null,
    );
    final isValid =
        condition._isEquality ||
        (quoted == null && num.tryParse(condition._value) != null);
    return isValid ? condition : null;
  }

  String get text {
    return '$reference $_operator ${_isQuoted ? '"$_value"' : _value}';
  }

  /// Whether this compares with null, and not with the text `null`.
  bool get _isNull => _value == 'null' && !_isQuoted;

  bool get _isEquality => _operator == '==' || _operator == '!=';

  /// Compares the property in the [sections] of a component.
  ///
  /// Throws a [FlameCliException] if the reference is ambiguous, or if the
  /// property has a type that can't be compared like this.
  PropertyResult check(List<ComponentSection> sections) {
    var property = findProperty(sections, reference);
    int? coordinate;
    if (property == null) {
      coordinate = reference.endsWith('.x')
          ? 0
          : reference.endsWith('.y')
          ? 1
          : null;
      if (coordinate != null) {
        final vector = findProperty(
          sections,
          reference.substring(0, reference.length - 2),
        );
        property = vector?.type == 'vector2' ? vector : null;
      }
    }
    if (property == null) {
      final failed = sections.where((s) => s.error != null).firstOrNull;
      return (
        holds: false,
        isMissing: true,
        problem: failed == null
            ? null
            : 'the section ${failed.title} could not be read: ${failed.error}',
      );
    }
    if (property.error case final error?) {
      return (
        holds: false,
        isMissing: false,
        problem: 'the property $reference could not be read: $error',
      );
    }
    final isVector = property.type == 'vector2';
    if (isVector && coordinate == null && !_isNull) {
      _fail('is a vector, compare $reference.x or $reference.y instead');
    }
    final value = property.value;
    return (
      holds: _compare(
        property,
        coordinate != null && value is List ? value[coordinate] : value,
      ),
      isMissing: false,
      problem: null,
    );
  }

  bool _compare(ComponentProperty property, Object? actual) {
    if (_isNull) {
      return (actual == null) == (_operator == '==');
    }
    final isNumeric = const {
      'double',
      'int',
      'vector2',
    }.contains(property.type);
    if (!isNumeric) {
      if (!_isEquality) {
        _fail('is not a number, so it can only be compared with == and !=');
      }
      final expected = _expectedText(property);
      final isEqual =
          actual != null && _normalize(property, actual) == expected;
      return isEqual == (_operator == '==');
    }

    var expected = num.tryParse(_value);
    if (expected == null) {
      _fail('is a number, but it is compared with $_value');
    }
    if (property.type == 'vector2') {
      // The coordinates are float32 in the game.
      expected = Float32List.fromList([expected.toDouble()]).first;
    }
    if (actual == null) {
      return _operator == '!=';
    }
    // The numbers that JSON doesn't have, like NaN, are sent as text.
    final number = actual is num ? actual : double.parse('$actual');
    return switch (_operator) {
      '<' => number < expected,
      '<=' => number <= expected,
      '>' => number > expected,
      '>=' => number >= expected,
      '==' => number == expected,
      _ => number != expected,
    };
  }

  /// The value to compare with, which has to be one that the property can have
  /// if those are known, since the condition would otherwise never hold.
  String _expectedText(ComponentProperty property) {
    final values = property.values;
    if (property.type == 'bool' && _value != 'true' && _value != 'false') {
      _fail('is a boolean, but it is compared with $_value');
    }
    if (values != null && !values.contains(_value)) {
      _fail('is one of ${values.join(', ')}, but it is compared with $_value');
    }
    if (property.type == 'color' &&
        !RegExp(r'^#[0-9a-fA-F]{8}$').hasMatch(_value)) {
      _fail('is a color like #AARRGGBB, but it is compared with $_value');
    }
    return _normalize(property, _value);
  }

  String _normalize(ComponentProperty property, Object value) {
    return switch (property.type) {
      'color' => '$value'.toUpperCase(),
      'anchor' => '$value'.replaceAll(' ', ''),
      _ => '$value',
    };
  }

  Never _fail(String reason) {
    throw FlameCliException(
      'The property $reference $reason.',
      exitCode: ExitCode.data,
    );
  }
}
