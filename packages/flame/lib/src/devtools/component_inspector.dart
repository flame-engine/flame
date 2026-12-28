import 'dart:async';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/src/devtools/dev_tools_service.dart';
import 'package:flutter/foundation.dart' show ValueSetter;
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
  /// changed, so the title has to be unique among the sections that are
  /// registered for a component. It can be the same as the title of a section
  /// that is built into Flame.
  required final String title,

  /// The properties in the order that they are shown, with unique names.
  required final List<InspectorProperty> properties,
});

/// A property of a component that is shown in the devtools extension, and that
/// can be edited there if it has a setter.
///
/// The getter and setter stay in the game, only the description of the property
/// and its current value are sent to the extension.
///
/// The value can't be null, unless the property is created with the `nullable`
/// method of its type, like [DoubleProperty.nullable].
///
/// This has no type argument for the value, since a list of properties would
/// otherwise prevent the type of an [EnumProperty] in it from being inferred.
sealed class const InspectorProperty(
  /// The name that identifies the property within its section.
  final String name, {

  /// The label that is shown in the extension, which is the [name] by default.
  final String? label,

  /// Describes the property in the tooltip of its label.
  final String? description,
}) {
  /// Describes the property and its current value with JSON compatible values.
  ///
  /// If the getter throws, there is an `error` instead of the `value`. A
  /// `value` that is null means that the property is null in the game.
  @internal
  Map<String, Object?> toJson();

  /// Sets the property to the value that [text] stands for, or to null if
  /// [text] is null.
  ///
  /// Returns why the value can't be set, or null if it was set.
  @internal
  Future<String?> write(String? text);
}

/// An [InspectorProperty] with a value of type [T].
sealed class const _TypedProperty<T extends Object?>(
  super.name, {

  /// Reads the current value from the component.
  required final T Function() get,

  /// Changes the value of the component, or null if the property is read-only.
  ///
  /// If it returns a future, the value counts as set when that completes.
  final FutureOr<void> Function(T value)? set,
  super.label,
  super.description,
}) extends InspectorProperty {
  /// The name of the type in the JSON that is sent to the extension.
  String get _type;

  /// Describes the valid values, to be used after "expected" in an error.
  String get _expected;

  /// The keys that only this type of property has in the JSON.
  Map<String, Object?> get _constraints => const {};

  /// Returns the JSON compatible value for [value], which is only null if the
  /// [value] is null.
  Object? _encode(T value);

  /// Returns the value that [text] stands for, or null if it isn't valid.
  T? _parse(String text);

  @override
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
      if (error == null) 'value': value,
      'error': ?error,
      'editable': set != null,
      if (null is T) 'nullable': true,
      'label': ?label,
      'description': ?description,
      ..._constraints,
    };
  }

  @override
  Future<String?> write(String? text) async {
    final set = this.set;
    if (set == null) {
      return 'The property $name is read-only.';
    }
    final value = text == null ? null : _parse(text);
    final isValid = value != null || (text == null && null is T);
    if (!isValid) {
      return 'Invalid value for $name, expected $_expected: $text';
    }
    await set(value as T);
    return null;
  }
}

/// Makes the [_property] nullable, which describes and parses the values that
/// aren't null.
///
/// It is separate from the other properties, so that the `get` and `set` of
/// those don't have to handle null.
class _NullableProperty<T extends Object>(
  final _TypedProperty<T> _property, {
  required super.get,
  super.set,
}) extends _TypedProperty<T?> {
  this
    : super(
        _property.name,
        label: _property.label,
        description: _property.description,
      );

  @override
  String get _type => _property._type;

  @override
  String get _expected => _property._expected;

  @override
  Map<String, Object?> get _constraints => _property._constraints;

  @override
  Object? _encode(T? value) => value == null ? null : _property._encode(value);

  @override
  T? _parse(String text) => _property._parse(text);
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
}) extends _TypedProperty<double> {
  /// Like [DoubleProperty.new], but with a value that can be null.
  ///
  /// If it has a [set], it can be set to null in the extension.
  static InspectorProperty nullable(
    String name, {
    required double? Function() get,
    FutureOr<void> Function(double? value)? set,
    String? label,
    String? description,
    double? step,
    double? min,
    double? max,
  }) {
    return _NullableProperty(
      DoubleProperty(
        name,
        get: () => get()!,
        label: label,
        description: description,
        step: step,
        min: min,
        max: max,
      ),
      get: get,
      set: set,
    );
  }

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
}) extends _TypedProperty<int> {
  /// Like [IntProperty.new], but with a value that can be null.
  ///
  /// If it has a [set], it can be set to null in the extension.
  static InspectorProperty nullable(
    String name, {
    required int? Function() get,
    FutureOr<void> Function(int? value)? set,
    String? label,
    String? description,
    int? min,
    int? max,
  }) {
    return _NullableProperty(
      IntProperty(
        name,
        get: () => get()!,
        label: label,
        description: description,
        min: min,
        max: max,
      ),
      get: get,
      set: set,
    );
  }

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
}) extends _TypedProperty<bool> {
  /// Like [BoolProperty.new], but with a value that can be null.
  ///
  /// If it has a [set], it can be set to null in the extension.
  static InspectorProperty nullable(
    String name, {
    required bool? Function() get,
    // A function type with a bool parameter isn't allowed by the linter in all
    // supported versions. The setter can be asynchronous here too.
    ValueSetter<bool?>? set,
    String? label,
    String? description,
  }) {
    return _NullableProperty(
      BoolProperty(
        name,
        get: () => get()!,
        label: label,
        description: description,
      ),
      get: get,
      set: set,
    );
  }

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
}) extends _TypedProperty<String> {
  /// Like [StringProperty.new], but with a value that can be null.
  ///
  /// If it has a [set], it can be set to null in the extension.
  static InspectorProperty nullable(
    String name, {
    required String? Function() get,
    FutureOr<void> Function(String? value)? set,
    String? label,
    String? description,
  }) {
    return _NullableProperty(
      StringProperty(
        name,
        get: () => get()!,
        label: label,
        description: description,
      ),
      get: get,
      set: set,
    );
  }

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

  /// How much a coordinate changes per logical pixel when its label is dragged
  /// in the extension, which is 1 by default.
  final double? step,

  /// The label of the field for the x coordinate, which is `X` by default.
  final String? xLabel,

  /// The label of the field for the y coordinate, which is `Y` by default.
  final String? yLabel,

  /// Describes the x coordinate in the tooltip of its label, which is the
  /// [description] by default.
  final String? xDescription,

  /// Describes the y coordinate in the tooltip of its label, which is the
  /// [description] by default.
  final String? yDescription,
}) extends _TypedProperty<Vector2> {
  /// Like [Vector2Property.new], but with a value that can be null.
  ///
  /// If it has a [set], it can be set to null in the extension.
  static InspectorProperty nullable(
    String name, {
    required Vector2? Function() get,
    FutureOr<void> Function(Vector2? value)? set,
    String? label,
    String? description,
    double? step,
    String? xLabel,
    String? yLabel,
    String? xDescription,
    String? yDescription,
  }) {
    return _NullableProperty(
      Vector2Property(
        name,
        get: () =>
            get() ?? (throw StateError('It is null, so x and y are needed.')),
        label: label,
        description: description,
        step: step,
        xLabel: xLabel,
        yLabel: yLabel,
        xDescription: xDescription,
        yDescription: yDescription,
      ),
      get: get,
      set: set,
    );
  }

  @override
  String get _type => 'vector2';

  @override
  Map<String, Object?> get _constraints => {
    'step': ?step,
    'xLabel': ?xLabel,
    'yLabel': ?yLabel,
    'xDescription': ?xDescription,
    'yDescription': ?yDescription,
  };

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
}) extends _TypedProperty<Anchor> {
  /// Like [AnchorProperty.new], but with a value that can be null.
  ///
  /// If it has a [set], it can be set to null in the extension.
  static InspectorProperty nullable(
    String name, {
    required Anchor? Function() get,
    FutureOr<void> Function(Anchor? value)? set,
    String? label,
    String? description,
  }) {
    return _NullableProperty(
      AnchorProperty(
        name,
        get: () => get()!,
        label: label,
        description: description,
      ),
      get: get,
      set: set,
    );
  }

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

/// A property with one of the values of an enum, shown as a dropdown.
class const EnumProperty<T extends Enum>(
  super.name, {
  required super.get,

  /// The values that can be chosen, which are usually all `values` of the enum.
  required final List<T> values,
  super.set,
  super.label,
  super.description,
}) extends _TypedProperty<T> {
  /// Like [EnumProperty.new], but with a value that can be null.
  ///
  /// If it has a [set], it can be set to null in the extension.
  static InspectorProperty nullable<T extends Enum>(
    String name, {
    required T? Function() get,
    required List<T> values,
    FutureOr<void> Function(T? value)? set,
    String? label,
    String? description,
  }) {
    return _NullableProperty(
      EnumProperty(
        name,
        get: () => get()!,
        label: label,
        description: description,
        values: values,
      ),
      get: get,
      set: set,
    );
  }

  @override
  String get _type => 'enum';

  @override
  String get _expected {
    return 'one of ${values.map((value) => value.name).join(', ')}';
  }

  @override
  Map<String, Object?> get _constraints => {
    'values': [for (final value in values) value.name],
  };

  @override
  Object _encode(T value) => value.name;

  @override
  T? _parse(String text) {
    return values.where((value) => value.name == text).firstOrNull;
  }
}

/// A property with a [Color], shown as a swatch and a field with its hex code.
///
/// The code is `#AARRGGBB`, with the alpha first like in the constructor of
/// [Color]. It is in the sRGB color space with 8 bits per channel, so a color
/// with more precision, or from a wider color space, is rounded to the closest
/// color that has a code.
class const ColorProperty(
  super.name, {
  required super.get,
  super.set,
  super.label,
  super.description,
}) extends _TypedProperty<Color> {
  /// Like [ColorProperty.new], but with a value that can be null.
  ///
  /// If it has a [set], it can be set to null in the extension.
  static InspectorProperty nullable(
    String name, {
    required Color? Function() get,
    FutureOr<void> Function(Color? value)? set,
    String? label,
    String? description,
  }) {
    return _NullableProperty(
      ColorProperty(
        name,
        get: () => get()!,
        label: label,
        description: description,
      ),
      get: get,
      set: set,
    );
  }

  static final _code = RegExp(r'^#([0-9a-fA-F]{8})$');

  @override
  String get _type => 'color';

  @override
  String get _expected => 'a color like #AARRGGBB';

  @override
  Object _encode(Color value) {
    final argb = value.withValues(colorSpace: ColorSpace.sRGB).toARGB32();
    return '#${argb.toRadixString(16).padLeft(8, '0').toUpperCase()}';
  }

  @override
  Color? _parse(String text) {
    final code = _code.firstMatch(text)?[1];
    return code == null ? null : Color(int.parse(code, radix: 16));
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
