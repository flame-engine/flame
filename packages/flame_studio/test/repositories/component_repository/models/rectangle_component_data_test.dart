import 'package:flame_studio/repositories/repositories.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(RectangleComponentData, () {
    const component = RectangleComponentData(
      name: 'Player',
      position: ComponentPosition(x: 1, y: 2),
      anchor: ComponentAnchor.center,
      angle: ComponentAngle(radians: 1.5),
      size: ComponentSize(width: 10, height: 20),
      paint: ComponentPaint(color: 0xFF00FF00, style: PaintStyle.stroke),
      cornerRadius: ComponentCornerRadius(radius: 4),
      children: [RectangleComponentData(name: 'rectangle1')],
    );

    test('supports value equality', () {
      expect(
        const RectangleComponentData(name: 'Player'),
        equals(const RectangleComponentData(name: 'Player')),
      );
      expect(
        component,
        isNot(equals(const RectangleComponentData(name: 'Player'))),
      );
    });

    test('is a rectangle with a position, a size and a paint', () {
      expect(component.type, equals(ComponentType.rectangle));
      expect(component, isA<PositionedComponent>());
      expect(component, isA<AnchoredComponent>());
      expect(component, isA<RotatedComponent>());
      expect(component, isA<SizedComponent>());
      expect(component, isA<PaintedComponent>());
      expect(component, isA<RoundedComponent>());
    });

    test('round-trips through JSON', () {
      expect(ComponentData.fromJson(component.toJson()), equals(component));
    });

    test('toJson includes the type, properties and children', () {
      expect(
        component.toJson(),
        equals({
          'name': 'Player',
          'type': 'rectangle',
          'children': [
            {
              'name': 'rectangle1',
              'type': 'rectangle',
              'children': <Object>[],
              'position': {'x': 0.0, 'y': 0.0},
              'anchor': {'x': 0.0, 'y': 0.0},
              'angle': {'radians': 0.0},
              'size': {'width': 50.0, 'height': 50.0},
              'paint': {'color': 0xFFFFFFFF, 'style': 'fill'},
              'cornerRadius': {'radius': 0.0},
            },
          ],
          'position': {'x': 1.0, 'y': 2.0},
          'anchor': {'x': 0.5, 'y': 0.5},
          'angle': {'radians': 1.5},
          'size': {'width': 10.0, 'height': 20.0},
          'paint': {'color': 0xFF00FF00, 'style': 'stroke'},
          'cornerRadius': {'radius': 4.0},
        }),
      );
    });

    test('copyWithPosition replaces only the position', () {
      const position = ComponentPosition(x: 5, y: 6);
      final copy = component.copyWithPosition(position);

      expect(copy.position, equals(position));
      expect(
        copy.toJson()..remove('position'),
        equals(component.toJson()..remove('position')),
      );
    });

    test('copyWithAnchor replaces only the anchor', () {
      const anchor = ComponentAnchor(x: 0.25, y: 1);
      final copy = component.copyWithAnchor(anchor);

      expect(copy.anchor, equals(anchor));
      expect(
        copy.toJson()..remove('anchor'),
        equals(component.toJson()..remove('anchor')),
      );
    });

    test('is anchored at its top left corner when saved without an '
        'anchor', () {
      final json = component.toJson()..remove('anchor');

      expect(
        (ComponentData.fromJson(json) as AnchoredComponent).anchor,
        equals(ComponentAnchor.topLeft),
      );
    });

    test('copyWithAngle replaces only the angle', () {
      const angle = ComponentAngle(radians: 3);
      final copy = component.copyWithAngle(angle);

      expect(copy.angle, equals(angle));
      expect(
        copy.toJson()..remove('angle'),
        equals(component.toJson()..remove('angle')),
      );
    });

    test('is not rotated when saved without an angle', () {
      final json = component.toJson()..remove('angle');

      expect(
        (ComponentData.fromJson(json) as RotatedComponent).angle,
        equals(ComponentAngle.zero),
      );
    });

    test('copyWithSize replaces only the size', () {
      const size = ComponentSize(width: 1, height: 2);
      final copy = component.copyWithSize(size);

      expect(copy.size, equals(size));
      expect(
        copy.toJson()..remove('size'),
        equals(component.toJson()..remove('size')),
      );
    });

    test('copyWithPaint replaces only the paint', () {
      const paint = ComponentPaint(color: 0xFF0000FF);
      final copy = component.copyWithPaint(paint);

      expect(copy.paint, equals(paint));
      expect(
        copy.toJson()..remove('paint'),
        equals(component.toJson()..remove('paint')),
      );
    });

    test('copyWithCornerRadius replaces only the corner radius', () {
      const cornerRadius = ComponentCornerRadius(radius: 9);
      final copy = component.copyWithCornerRadius(cornerRadius);

      expect(copy.cornerRadius, equals(cornerRadius));
      expect(
        copy.toJson()..remove('cornerRadius'),
        equals(component.toJson()..remove('cornerRadius')),
      );
    });

    test('has square corners when saved without a corner radius', () {
      final json = component.toJson()..remove('cornerRadius');

      expect(
        (ComponentData.fromJson(json) as RoundedComponent).cornerRadius,
        equals(ComponentCornerRadius.zero),
      );
    });

    test('copyWithName replaces only the name', () {
      final copy = component.copyWithName('Enemy');

      expect(copy.name, equals('Enemy'));
      expect(
        copy.toJson()..remove('name'),
        equals(component.toJson()..remove('name')),
      );
    });

    test('copyWithChildren replaces only the children', () {
      final copy = component.copyWithChildren(const []);

      expect(copy.children, isEmpty);
      expect(
        copy.toJson()..remove('children'),
        equals(component.toJson()..remove('children')),
      );
    });
  });
}
