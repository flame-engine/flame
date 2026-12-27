import 'package:flame/components.dart';
import 'package:flame/src/devtools/dev_tools_service.dart';
import 'package:meta/meta.dart';

/// Describes the properties of a component that the devtools extension should
/// show when the component is selected, or returns null for the components
/// that it doesn't apply to.
///
/// It is registered with [DevToolsService.registerInspector].
typedef ComponentInspector = InspectorSection? Function(Component component);

/// A titled group of properties of a component in the devtools extension,
/// which is returned by a [ComponentInspector].
class const InspectorSection({
  /// The title that is shown above the [properties].
  ///
  /// A property is found by the title of its section and its name when it is
  /// changed, so the title has to be unique among the sections of a component.
  required final String title,

  /// The properties in the order that they are shown, with unique names.
  required final List<InspectorProperty<Object>> properties,
});

/// A property of a component that is shown in the devtools extension, and that
/// can be edited there if it has a [set].
///
/// [get] and [set] stay in the game, only the description of the property and
/// its current value are sent to the extension.
sealed class const InspectorProperty<T extends Object>(
  /// The name that identifies the property within its section.
  final String name, {

  /// Reads the current value from the component.
  required final T Function() get,

  /// Changes the value of the component, or null if the property is read-only.
  final void Function(T value)? set,

  /// The label that is shown in the extension, which is the [name] by default.
  final String? label,

  /// Describes the property in the tooltip of its label.
  final String? description,
}) {
  /// The name of the type in the JSON that is sent to the extension.
  String get _type;

  /// Describes the valid values, to be used after "expected" in an error.
  String get _expected;

  /// The keys that only this type of property has in the JSON.
  Map<String, Object?> get _constraints => const {};

  Object _encode(T value);

  /// Returns the value that [text] stands for, or null if it isn't valid.
  T? _parse(String text);

  /// Describes the property and its current value with JSON compatible values.
  ///
  /// If [get] throws, there is an `error` instead of the `value`.
  @internal
  Map<String, Object?> toJson() {
    Object? value;
    String? error;
    try {
      value = _encode(get());
    } on Object catch (e) {
      error = '$e';
    }
    return {
      'name': name,
      'type': _type,
      'value': ?value,
      'error': ?error,
      'editable': set != null,
      'label': ?label,
      'description': ?description,
      ..._constraints,
    };
  }

  /// Sets the property to the value that [text] stands for.
  ///
  /// Returns why the value can't be set, or null if it was set.
  @internal
  String? write(String text) {
    final set = this.set;
    if (set == null) {
      return 'The property $name is read-only.';
    }
    final value = _parse(text);
    if (value == null) {
      return 'Invalid value for $name, expected $_expected: $text';
    }
    set(value);
    return null;
  }
}

/// A property with a floating-point number.
class const DoubleProperty(
  super.name, {
  required super.get,
  super.set,
  super.label,
  super.description,

  /// How much the value changes per logical pixel when the label is dragged in
  /// the extension, which is 1 by default.
  final double? step,

  /// The lowest value that can be set, if there is one.
  final double? min,

  /// The highest value that can be set, if there is one.
  final double? max,
}) extends InspectorProperty<double> {
  @override
  String get _type => 'double';

  @override
  String get _expected => 'a number${_describeRange(min, max)}';

  @override
  Map<String, Object?> get _constraints => {
    'step': ?step,
    'min': ?min,
    'max': ?max,
  };

  @override
  Object _encode(double value) => _encodeDouble(value);

  @override
  double? _parse(String text) {
    final value = _parseFinite(text);
    return value != null && _isInRange(value, min, max) ? value : null;
  }
}

/// A property with a whole number.
class const IntProperty(
  super.name, {
  required super.get,
  super.set,
  super.label,
  super.description,

  /// The lowest value that can be set, if there is one.
  final int? min,

  /// The highest value that can be set, if there is one.
  final int? max,
}) extends InspectorProperty<int> {
  @override
  String get _type => 'int';

  @override
  String get _expected => 'a whole number${_describeRange(min, max)}';

  @override
  Map<String, Object?> get _constraints => {'min': ?min, 'max': ?max};

  @override
  Object _encode(int value) => value;

  @override
  int? _parse(String text) {
    final value = int.tryParse(text);
    return value != null && _isInRange(value, min, max) ? value : null;
  }
}

/// A property that is either true or false, shown as a checkbox.
class const BoolProperty(
  super.name, {
  required super.get,
  super.set,
  super.label,
  super.description,
}) extends InspectorProperty<bool> {
  @override
  String get _type => 'bool';

  @override
  String get _expected => 'true or false';

  @override
  Object _encode(bool value) => value;

  @override
  bool? _parse(String text) => bool.tryParse(text);
}

/// A property with a text.
class const StringProperty(
  super.name, {
  required super.get,
  super.set,
  super.label,
  super.description,
}) extends InspectorProperty<String> {
  @override
  String get _type => 'string';

  @override
  String get _expected => 'a text';

  @override
  Object _encode(String value) => value;

  @override
  String? _parse(String text) => text;
}

/// A property with a [Vector2], shown as a field for each coordinate.
///
/// The setter is given a new [Vector2] every time.
class const Vector2Property(
  super.name, {
  required super.get,
  super.set,
  super.label,
  super.description,
}) extends InspectorProperty<Vector2> {
  @override
  String get _type => 'vector2';

  @override
  String get _expected => 'two numbers like 1.5,2';

  @override
  Object _encode(Vector2 value) => [
    _encodeDouble(value.x),
    _encodeDouble(value.y),
  ];

  /// A coordinate that is left out keeps its current value, so that changing
  /// one of them doesn't reset the other one if the game changed it meanwhile.
  @override
  Vector2? _parse(String text) {
    final parts = text.split(',').map((part) => part.trim()).toList();
    if (parts.length != 2 || parts.every((part) => part.isEmpty)) {
      return null;
    }
    final [xText, yText] = parts;
    final x = xText.isEmpty ? get().x : _parseFinite(xText);
    final y = yText.isEmpty ? get().y : _parseFinite(yText);
    return x == null || y == null ? null : Vector2(x, y);
  }
}

/// A property with an [Anchor], shown as a grid of the predefined anchors.
class const AnchorProperty(
  super.name, {
  required super.get,
  super.set,
  super.label,
  super.description,
}) extends InspectorProperty<Anchor> {
  static final _custom = RegExp(r'^Anchor\(([^,]+),([^)]+)\)$');

  @override
  String get _type => 'anchor';

  @override
  String get _expected => 'an anchor like center or Anchor(0.2, 0.3)';

  @override
  Object _encode(Anchor value) => value.name;

  // Anchor.valueOf isn't used since it fails an assert for an invalid name.
  @override
  Anchor? _parse(String text) {
    for (final anchor in Anchor.values) {
      if (anchor.name == text) {
        return anchor;
      }
    }
    final match = _custom.firstMatch(text);
    if (match == null) {
      return null;
    }
    final x = _parseFinite(match[1]!);
    final y = _parseFinite(match[2]!);
    return x == null || y == null ? null : Anchor(x, y);
  }
}

/// JSON has no NaN or infinity, so those are encoded as strings.
Object _encodeDouble(double value) => value.isFinite ? value : '$value';

double? _parseFinite(String text) {
  final value = double.tryParse(text);
  return value != null && value.isFinite ? value : null;
}

bool _isInRange(num value, num? min, num? max) {
  return (min == null || value >= min) && (max == null || value <= max);
}

String _describeRange(num? min, num? max) {
  return switch ((min, max)) {
    (null, null) => '',
    (final min?, null) => ' of at least $min',
    (null, final max?) => ' of at most $max',
    (final min?, final max?) => ' from $min to $max',
  };
}
