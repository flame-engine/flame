import 'package:flame_devtools/component_rendering.dart';
import 'package:flame_devtools/material.dart';
import 'package:flame_devtools/widgets/rendering_fields.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ComponentRendering', () {
    test('reads the values from the attributes', () {
      final rendering = ComponentRendering.fromAttributes({
        'priority': 0,
        'isVisible': false,
        'opacity': 1,
      });

      expect(rendering.isVisible, isFalse);
      expect(rendering.opacity, 1.0);
    });

    test('leaves out the values that the component does not have', () {
      final rendering = ComponentRendering.fromAttributes({'priority': 0});

      expect(rendering.isVisible, isNull);
      expect(rendering.opacity, isNull);
    });

    test('applies to a component with either value', () {
      expect(ComponentRendering.appliesTo({'isVisible': true}), isTrue);
      expect(ComponentRendering.appliesTo({'opacity': 0.5}), isTrue);
      expect(ComponentRendering.appliesTo({'priority': 0}), isFalse);
    });
  });

  group('RenderingFields', () {
    Future<void> pumpFields(
      WidgetTester tester,
      ComponentRendering rendering, {
      ValueChanged<bool>? onVisibleChanged,
      ValueChanged<double>? onOpacityChanged,
    }) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RenderingFields(
              componentId: 1,
              rendering: rendering,
              onVisibleChanged: onVisibleChanged ?? (_) {},
              onOpacityChanged: onOpacityChanged ?? (_) {},
            ),
          ),
        ),
      );
    }

    testWidgets('shows both fields', (tester) async {
      await pumpFields(
        tester,
        const ComponentRendering(isVisible: true, opacity: 0.5),
      );

      expect(find.text('Rendering'), findsOneWidget);
      expect(find.text('Visible'), findsOneWidget);
      expect(find.text('Opacity'), findsOneWidget);
      expect(find.text('0.5'), findsOneWidget);
    });

    testWidgets('only shows the visibility', (tester) async {
      await pumpFields(tester, const ComponentRendering(isVisible: true));

      expect(find.text('Visible'), findsOneWidget);
      expect(find.text('Opacity'), findsNothing);
    });

    testWidgets('only shows the opacity', (tester) async {
      await pumpFields(tester, const ComponentRendering(opacity: 1));

      expect(find.text('Visible'), findsNothing);
      expect(find.text('Opacity'), findsOneWidget);
    });

    testWidgets('shows nothing without either', (tester) async {
      await pumpFields(tester, const ComponentRendering());

      expect(find.text('Rendering'), findsNothing);
    });

    testWidgets('sends the visibility when the checkbox is toggled', (
      tester,
    ) async {
      final sent = <bool>[];
      await pumpFields(
        tester,
        const ComponentRendering(isVisible: true),
        onVisibleChanged: sent.add,
      );

      await tester.tap(find.byType(Checkbox));

      expect(sent, [false]);
    });

    testWidgets('rounds the opacity that the paint stores', (tester) async {
      await pumpFields(
        tester,
        const ComponentRendering(opacity: 0.2509803921568627),
      );

      expect(find.text('0.25'), findsOneWidget);
    });

    testWidgets('keeps the opacity from 0 to 1', (tester) async {
      final sent = <double>[];
      await pumpFields(
        tester,
        const ComponentRendering(opacity: 0.5),
        onOpacityChanged: sent.add,
      );

      await tester.tap(find.byIcon(Icons.add));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pump();

      expect(sent, [1.0]);
    });
  });
}
