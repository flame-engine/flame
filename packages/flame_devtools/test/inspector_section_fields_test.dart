import 'package:flame_devtools/component_inspector_snapshot.dart';
import 'package:flame_devtools/material.dart';
import 'package:flame_devtools/widgets/inspector_section_fields.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _property(
  String type,
  Object value, {
  bool editable = true,
  Map<String, dynamic> extra = const {},
}) {
  return {
    'name': 'prop',
    'type': type,
    'value': value,
    'editable': editable,
    ...extra,
  };
}

void main() {
  group('InspectorSectionFields', () {
    late List<(String, String)> sent;

    setUp(() => sent = []);

    Future<void> pumpSection(
      WidgetTester tester,
      Map<String, dynamic> json, {
      Future<void> Function(String, String)? onChanged,
    }) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InspectorSectionFields(
              componentId: 1,
              section: InspectorSectionSnapshot.fromJson(json),
              onChanged:
                  onChanged ??
                  (property, value) async => sent.add((property, value)),
            ),
          ),
        ),
      );
    }

    Future<void> pumpProperty(
      WidgetTester tester,
      Map<String, dynamic> property, {
      Future<void> Function(String, String)? onChanged,
    }) {
      return pumpSection(
        tester,
        {
          'title': 'Player',
          'properties': [property],
        },
        onChanged: onChanged,
      );
    }

    testWidgets('edits a double within its range', (tester) async {
      await pumpProperty(
        tester,
        _property('double', 0.5, extra: {'min': 0, 'max': 1, 'step': 0.01}),
      );
      expect(find.text('Player'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.add));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '2');
      await tester.pump();

      expect(sent, [('prop', '1.0')]);
      expect(find.text('Must be from 0.0 to 1.0'), findsOneWidget);
    });

    testWidgets('drags a double by its step', (tester) async {
      await pumpProperty(
        tester,
        _property('double', 0.5, extra: {'step': 0.01}),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('prop')),
      );
      await gesture.moveBy(const Offset(30, 0));
      await gesture.moveBy(const Offset(10, 0));
      await gesture.up();
      await tester.pump();

      // The first move is only partly used to recognize the drag.
      final value = double.parse(sent.last.$2);
      expect(value, inExclusiveRange(0.5, 1.0));
    });

    testWidgets('edits an int', (tester) async {
      await pumpProperty(tester, _property('int', 3));

      await tester.tap(find.byIcon(Icons.remove));

      expect(sent, [('prop', '2')]);
    });

    testWidgets('edits a bool', (tester) async {
      await pumpProperty(tester, _property('bool', false));

      await tester.tap(find.byType(Checkbox));

      expect(sent, [('prop', 'true')]);
    });

    testWidgets('edits a string', (tester) async {
      await pumpProperty(tester, _property('string', 'Ember'));

      await tester.enterText(find.byType(TextField), 'Flame');

      expect(sent, [('prop', 'Flame')]);
    });

    testWidgets('edits one coordinate of a vector', (tester) async {
      await pumpProperty(tester, _property('vector2', [1, 2.5]));

      await tester.enterText(find.byType(TextField).first, '5');
      await tester.enterText(find.byType(TextField).last, '6');

      expect(sent, [('prop', '5.0,'), ('prop', ',6.0')]);
    });

    testWidgets('edits an anchor', (tester) async {
      await pumpProperty(tester, _property('anchor', 'topLeft'));

      await tester.tap(find.byKey(const Key('anchor_cell_center')));

      expect(sent, [('prop', 'center')]);
    });

    testWidgets('shows a read-only property of every type as text', (
      tester,
    ) async {
      for (final (type, value) in [
        ('double', 0.5),
        ('int', 3),
        ('bool', true),
        ('string', 'Ember'),
        ('vector2', [1.0, 2.0]),
        ('anchor', 'center'),
      ]) {
        await pumpProperty(tester, _property(type, value, editable: false));

        expect(find.text('prop: $value'), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(find.byType(Checkbox), findsNothing);
        expect(find.byType(IconButton), findsNothing);
      }
    });

    testWidgets('shows a type that it does not know as text', (tester) async {
      await pumpProperty(tester, _property('color', '#ff0000'));

      expect(find.text('prop: #ff0000'), findsOneWidget);
    });

    testWidgets('shows a number that JSON does not have', (tester) async {
      await pumpProperty(tester, _property('double', 'NaN'));

      expect(find.text('NaN'), findsOneWidget);
    });

    testWidgets('uses the label and the description', (tester) async {
      await pumpProperty(
        tester,
        _property(
          'bool',
          true,
          extra: {'label': 'Invincible', 'description': 'Takes no damage.'},
        ),
      );

      expect(find.text('Invincible'), findsOneWidget);
      expect(find.byTooltip('Takes no damage.'), findsOneWidget);
    });

    testWidgets('shows the error of an inspector that failed', (tester) async {
      await pumpSection(tester, {'title': 'Player', 'error': 'Bad state: no'});

      expect(find.text('Player'), findsOneWidget);
      expect(
        find.text('The inspector failed: Bad state: no'),
        findsOneWidget,
      );
    });

    testWidgets('shows when the game rejects a value, until it is accepted', (
      tester,
    ) async {
      var isRejected = true;
      await pumpProperty(
        tester,
        _property('int', 3),
        onChanged: (_, _) async {
          if (isRejected) {
            throw Exception('rejected');
          }
        },
      );

      await tester.tap(find.byIcon(Icons.add));
      await tester.pump();
      await tester.pump();
      expect(find.text('Could not set prop'), findsOneWidget);

      isRejected = false;
      await tester.tap(find.byIcon(Icons.add));
      await tester.pump();
      await tester.pump();
      expect(find.text('Could not set prop'), findsNothing);
    });
  });
}
