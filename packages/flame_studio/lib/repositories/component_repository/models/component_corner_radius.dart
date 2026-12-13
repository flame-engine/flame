import 'package:equatable/equatable.dart';

/// {@template component_corner_radius}
/// The radius of the rounded corners of a component, such as a rectangle.
///
/// A [radius] of zero means square corners.
/// {@endtemplate}
class const ComponentCornerRadius({
  /// The radius of every corner.
  final double radius = 0,
}) extends Equatable {
  /// {@macro component_corner_radius}
  this;

  /// Creates a [ComponentCornerRadius] from its JSON representation.
  ///
  /// A missing or invalid value falls back to [zero], square corners.
  factory fromJson(Object? json) {
    final map = json is Map ? json : const <String, dynamic>{};
    final radius = map['radius'];
    return ComponentCornerRadius(
      radius: radius is num && radius >= 0 ? radius.toDouble() : 0,
    );
  }

  /// Square corners.
  static const zero = ComponentCornerRadius();

  /// Whether the corners are rounded.
  bool get isRounded => radius > 0;

  /// Returns a copy of this corner radius with the given fields replaced.
  ComponentCornerRadius copyWith({double? radius}) {
    return ComponentCornerRadius(radius: radius ?? this.radius);
  }

  /// Converts this corner radius to its JSON representation.
  Map<String, dynamic> toJson() => {'radius': radius};

  @override
  List<Object> get props => [radius];
}
