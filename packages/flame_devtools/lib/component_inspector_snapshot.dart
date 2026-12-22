/// A section that an inspector of the game returned for a component.
class const InspectorSectionSnapshot({
  required final String title,

  final List<InspectorPropertySnapshot> properties = const [],

  /// What the inspector threw, or null if it didn't.
  final String? error,
}) {
  factory InspectorSectionSnapshot.fromJson(Map<String, dynamic> json) {
    return InspectorSectionSnapshot(
      title: json['title'] as String,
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

  /// The value as it is in the JSON.
  required final Object? value,

  required final bool isEditable,
  final String? label,
  final String? description,
  final num? step,
  final num? min,
  final num? max,
}) {
  factory InspectorPropertySnapshot.fromJson(Map<String, dynamic> json) {
    return InspectorPropertySnapshot(
      name: json['name'] as String,
      type: json['type'] as String,
      value: json['value'],
      isEditable: json['editable'] as bool,
      label: json['label'] as String?,
      description: json['description'] as String?,
      step: json['step'] as num?,
      min: json['min'] as num?,
      max: json['max'] as num?,
    );
  }

  /// Reads a double from the JSON, where the values that JSON doesn't have,
  /// like NaN, are strings.
  static double parseDouble(Object? value) {
    return value is num ? value.toDouble() : double.parse(value! as String);
  }
}
