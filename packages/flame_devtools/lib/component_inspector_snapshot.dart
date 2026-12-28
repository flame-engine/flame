/// A section that an inspector of the game returned for a component.
class const InspectorSectionSnapshot({
  required final String title,

  /// Whether the section is built into Flame, and not registered by the game or
  /// another package, which can use the same titles.
  final bool isBuiltIn = false,

  final List<InspectorPropertySnapshot> properties = const [],

  /// Why the section has no properties, or null if nothing went wrong.
  final String? error,
}) {
  factory InspectorSectionSnapshot.fromJson(Map<String, dynamic> json) {
    return InspectorSectionSnapshot(
      title: json['title'] as String,
      isBuiltIn: json['builtIn'] as bool? ?? false,
      properties: [
        for (final property in json['properties'] as List? ?? const [])
          InspectorPropertySnapshot.fromJson(property as Map<String, dynamic>),
      ],
      error: json['error'] as String?,
    );
  }
}

/// A property in an [InspectorSectionSnapshot] with its value at the time that
/// it was read from the game.
class const InspectorPropertySnapshot({
  required final String name,

  /// The type that decides which field the property is shown with.
  ///
  /// It can be a type that the extension doesn't know, if the game uses a
  /// newer version of Flame.
  required final String type,

  /// The value as it is in the JSON, or null if there is an [error] or if the
  /// value is null in the game.
  required final Object? value,

  required final bool isEditable,

  /// Whether the value can be null.
  final bool isNullable = false,
  final String? label,
  final String? description,
  final num? step,
  final num? min,
  final num? max,

  /// The names of the values that an enum can be set to.
  final List<String> enumValues = const [],

  /// The labels and descriptions of the coordinates of a vector, if they are
  /// set.
  final String? xLabel,
  final String? yLabel,
  final String? xDescription,
  final String? yDescription,

  /// What the getter of the property threw, or null if it didn't.
  final String? error,
}) {
  factory InspectorPropertySnapshot.fromJson(Map<String, dynamic> json) {
    return InspectorPropertySnapshot(
      name: json['name'] as String,
      type: json['type'] as String,
      value: json['value'],
      isEditable: json['editable'] as bool,
      isNullable: json['nullable'] as bool? ?? false,
      label: json['label'] as String?,
      description: json['description'] as String?,
      step: json['step'] as num?,
      min: json['min'] as num?,
      max: json['max'] as num?,
      enumValues: (json['values'] as List? ?? const []).cast<String>(),
      xLabel: json['xLabel'] as String?,
      yLabel: json['yLabel'] as String?,
      xDescription: json['xDescription'] as String?,
      yDescription: json['yDescription'] as String?,
      error: json['error'] as String?,
    );
  }

  /// The label that the property is shown with.
  String get displayLabel => label ?? name;

  /// Reads a double from the JSON, where the values that JSON doesn't have,
  /// like NaN, are strings.
  static double parseDouble(Object? value) {
    return value is num ? value.toDouble() : double.parse(value! as String);
  }
}

/// Thrown when the game doesn't accept a new value for a property.
class const InspectorPropertyException(
  /// Why the value wasn't accepted.
  final String message,
) implements Exception {
  @override
  String toString() => message;
}
