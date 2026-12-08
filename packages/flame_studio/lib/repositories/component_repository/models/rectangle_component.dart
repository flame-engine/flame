part of 'component.dart';

/// {@template rectangle_component}
/// A rectangle with a position, an anchor, an angle, a size, a paint and
/// rounded corners.
/// {@endtemplate}
final class const RectangleComponent({
  required super.name,
  @override final ComponentPosition position = const ComponentPosition(),
  @override final ComponentAnchor anchor = ComponentAnchor.topLeft,
  @override final ComponentAngle angle = ComponentAngle.zero,
  @override final ComponentSize size = const ComponentSize(),
  @override final ComponentPaint paint = const ComponentPaint(),
  @override
  final ComponentCornerRadius cornerRadius = ComponentCornerRadius.zero,
  super.children,
}) extends Component
    implements
        PositionedComponent,
        AnchoredComponent,
        RotatedComponent,
        SizedComponent,
        PaintedComponent,
        RoundedComponent {
  /// {@macro rectangle_component}
  this;

  /// Reads the properties of a [RectangleComponent] from its JSON
  /// representation. Use [Component.fromJson], which also reads the
  /// children.
  factory _fromJson(Map<String, dynamic> json) {
    return RectangleComponent(
      name: json['name'] as String,
      position: ComponentPosition.fromJson(json['position']),
      anchor: ComponentAnchor.fromJson(json['anchor']),
      angle: ComponentAngle.fromJson(json['angle']),
      size: ComponentSize.fromJson(json['size']),
      paint: ComponentPaint.fromJson(json['paint']),
      cornerRadius: ComponentCornerRadius.fromJson(json['cornerRadius']),
    );
  }

  @override
  ComponentType get type => ComponentType.rectangle;

  @override
  RectangleComponent copyWithPosition(ComponentPosition position) {
    return _copyWith(position: position);
  }

  @override
  RectangleComponent copyWithAnchor(ComponentAnchor anchor) {
    return _copyWith(anchor: anchor);
  }

  @override
  RectangleComponent copyWithAngle(ComponentAngle angle) {
    return _copyWith(angle: angle);
  }

  @override
  RectangleComponent copyWithSize(ComponentSize size) {
    return _copyWith(size: size);
  }

  @override
  RectangleComponent copyWithPaint(ComponentPaint paint) {
    return _copyWith(paint: paint);
  }

  @override
  RectangleComponent copyWithCornerRadius(ComponentCornerRadius cornerRadius) {
    return _copyWith(cornerRadius: cornerRadius);
  }

  @override
  RectangleComponent copyWithName(String name) => _copyWith(name: name);

  @override
  RectangleComponent copyWithChildren(List<Component> children) {
    return _copyWith(children: children);
  }

  RectangleComponent _copyWith({
    String? name,
    ComponentPosition? position,
    ComponentAnchor? anchor,
    ComponentAngle? angle,
    ComponentSize? size,
    ComponentPaint? paint,
    ComponentCornerRadius? cornerRadius,
    List<Component>? children,
  }) {
    return RectangleComponent(
      name: name ?? this.name,
      position: position ?? this.position,
      anchor: anchor ?? this.anchor,
      angle: angle ?? this.angle,
      size: size ?? this.size,
      paint: paint ?? this.paint,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      children: children ?? this.children,
    );
  }

  @override
  Map<String, dynamic> toJson() => {
    ...super.toJson(),
    'position': position.toJson(),
    'anchor': anchor.toJson(),
    'angle': angle.toJson(),
    'size': size.toJson(),
    'paint': paint.toJson(),
    'cornerRadius': cornerRadius.toJson(),
  };

  @override
  List<Object> get props => [
    ...super.props,
    position,
    anchor,
    angle,
    size,
    paint,
    cornerRadius,
  ];
}
