import 'dart:async';

import 'package:flame_devtools/component_inspector_snapshot.dart';
import 'package:flame_devtools/material.dart';
import 'package:flame_devtools/widgets/color_form_field.dart';
import 'package:flame_devtools/widgets/incremental_number_form_field.dart';
import 'package:flame_devtools/widgets/inspector_section_fields.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _property(
  String type,
  Object? value, {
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
    late List<(String, String?)> sent;

    setUp(() => sent = []);

    Future<void> pumpSection(
      WidgetTester tester,
      Map<String, dynamic> json, {
      Future<void> Function(String, String?)? onChanged,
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
      Future<void> Function(String, String?)? onChanged,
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
      final value = double.parse(sent.last.$2!);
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

    testWidgets('uses the step, labels and descriptions of a vector', (
      tester,
    ) async {
      await pumpProperty(
        tester,
        _property(
          'vector2',
          [1, 2.5],
          extra: {
            'description': 'Both.',
            'step': 0.01,
            'xLabel': 'Width',
            'xDescription': 'The width.',
          },
        ),
      );

      final fields = tester
          .widgetList<IncrementalNumberFormField<double>>(
            find.byType(IncrementalNumberFormField<double>),
          )
          .toList();
      expect([for (final f in fields) f.label], ['Width', 'Y']);
      expect([for (final f in fields) f.tooltip], ['The width.', 'Both.']);
      expect([for (final f in fields) f.scrubStep], [0.01, 0.01]);
    });

    testWidgets('shows a title once that is also the label of its property', (
      tester,
    ) async {
      for (final (type, value) in [
        ('int', 3),
        ('string', 'Ember'),
        ('vector2', [1, 2]),
        ('anchor', 'center'),
      ]) {
        await pumpProperty(
          tester,
          _property(
            type,
            value,
            extra: {'label': 'Player', 'description': 'About it.'},
          ),
        );

        expect(find.text('Player'), findsOneWidget);
        expect(
          find.ancestor(
            of: find.text('Player'),
            matching: find.byWidgetPredicate(
              (w) => w is Tooltip && w.message!.startsWith('About it.'),
            ),
          ),
          findsOneWidget,
        );
      }
    });

    testWidgets('does not mix up a built-in and a registered section with the '
        'same title', (tester) async {
      Map<String, dynamic> section({required bool isBuiltIn}) => {
        'title': 'Player',
        if (isBuiltIn) 'builtIn': true,
        'properties': [_property('int', isBuiltIn ? 3 : 4)],
      };

      await pumpSection(tester, section(isBuiltIn: true));
      await tester.enterText(find.byType(TextField), '7');
      await pumpSection(tester, section(isBuiltIn: false));

      expect(find.text('4'), findsOneWidget);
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
        ('enum', 'running'),
        ('color', '#80FF0000'),
        ('string', null),
      ]) {
        await pumpProperty(tester, _property(type, value, editable: false));

        expect(find.text('prop: $value'), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(find.byType(Checkbox), findsNothing);
        expect(find.byType(IconButton), findsNothing);
      }
    });

    group('enum', () {
      const choices = {
        'values': ['idle', 'running'],
      };

      Future<void> choose(WidgetTester tester, String choice) async {
        await tester.tap(find.byType(DropdownButton<String?>));
        await tester.pumpAndSettle();
        await tester.tap(find.text(choice).last);
        await tester.pumpAndSettle();
      }

      testWidgets('is chosen from a dropdown', (tester) async {
        await pumpProperty(tester, _property('enum', 'idle', extra: choices));

        await choose(tester, 'running');

        expect(sent, [('prop', 'running')]);
        // The game hasn't changed the value.
        expect(
          tester
              .widget<DropdownButton<String?>>(
                find.byType(DropdownButton<String?>),
              )
              .value,
          'idle',
        );
        expect(find.byTooltip('Set to null'), findsNothing);
      });

      testWidgets('shows a value that is not one of the choices', (
        tester,
      ) async {
        await pumpProperty(tester, _property('enum', 'dead', extra: choices));

        expect(find.text('dead'), findsOneWidget);
        await choose(tester, 'idle');
        expect(sent, [('prop', 'idle')]);
      });

      testWidgets('has null as a choice if it is nullable', (tester) async {
        const extra = {...choices, 'nullable': true};
        await pumpProperty(tester, _property('enum', 'idle', extra: extra));
        await choose(tester, 'null');
        await pumpProperty(tester, _property('enum', null, extra: extra));
        expect(find.text('null'), findsOneWidget);
        await choose(tester, 'running');

        expect(sent, [('prop', null), ('prop', 'running')]);
      });
    });

    group('color', () {
      testWidgets('is edited with its code', (tester) async {
        await pumpProperty(tester, _property('color', '#80FF0000'));
        expect(
          tester.widget<ColorSwatchBox>(find.byType(ColorSwatchBox)).color,
          const Color(0x80FF0000),
        );

        await tester.enterText(find.byType(TextField), '#80FF00');
        await tester.pump();
        expect(find.text('Must be like #AARRGGBB'), findsOneWidget);
        expect(sent, isEmpty);

        await tester.enterText(find.byType(TextField), '#80FF00aa');
        await tester.pump();
        expect(find.text('Must be like #AARRGGBB'), findsNothing);
        expect(sent, [('prop', '#80FF00aa')]);
      });

      testWidgets('goes back to the value of the game after an edit', (
        tester,
      ) async {
        await pumpProperty(tester, _property('color', '#80FF0000'));

        for (final text in ['#80', '#FFFFFFFF']) {
          await tester.enterText(find.byType(TextField), text);
          FocusManager.instance.primaryFocus!.unfocus();
          await tester.pumpAndSettle();

          expect(find.text('#80FF0000'), findsOneWidget);
          expect(find.text('Must be like #AARRGGBB'), findsNothing);
        }
      });

      testWidgets('has a swatch when it is read-only', (tester) async {
        await pumpProperty(
          tester,
          _property('color', '#80FF0000', editable: false),
        );

        expect(find.byType(ColorSwatchBox), findsOneWidget);
      });
    });

    group('nullable', () {
      const nullable = {'nullable': true};

      testWidgets('can be set to null and back', (tester) async {
        for (final (type, value, initialValue) in [
          ('double', 0.5, '0.0'),
          ('int', 3, '0'),
          ('bool', true, 'false'),
          ('string', '', ''),
          ('vector2', [1.0, 2.0], '0,0'),
          ('anchor', 'center', 'topLeft'),
          ('color', '#80FF0000', '#FFFFFFFF'),
        ]) {
          sent.clear();
          await pumpProperty(tester, _property(type, value, extra: nullable));
          expect(find.text('prop: null'), findsNothing);
          await tester.tap(find.byTooltip('Set to null'));

          await pumpProperty(tester, _property(type, null, extra: nullable));
          expect(find.text('prop: null'), findsOneWidget);
          expect(find.byType(TextField), findsNothing);
          await tester.tap(find.byTooltip('Set a value'));

          expect(sent, [('prop', null), ('prop', initialValue)]);
        }
      });

      testWidgets('is set to a number within its range', (tester) async {
        for (final (type, range, initialValue) in [
          ('double', {'min': 2.5}, '2.5'),
          ('int', {'min': 2, 'max': 5}, '2'),
          ('int', {'max': -3}, '-3'),
          ('int', {'min': -3, 'max': 5}, '0'),
        ]) {
          sent.clear();
          await pumpProperty(
            tester,
            _property(type, null, extra: {...nullable, ...range}),
          );
          await tester.tap(find.byTooltip('Set a value'));

          expect(sent, [('prop', initialValue)]);
        }
      });

      testWidgets('has no buttons when it can not be edited', (tester) async {
        for (final property in [
          _property('int', null, editable: false, extra: nullable),
          _property('matrix', null, extra: nullable),
          _property('int', 3),
        ]) {
          await pumpProperty(tester, property);

          expect(find.byTooltip('Set a value'), findsNothing);
          expect(find.byTooltip('Set to null'), findsNothing);
        }
      });
    });

    testWidgets('shows a type that it does not know as text', (tester) async {
      await pumpProperty(tester, _property('matrix', '1,0,0,1'));

      expect(find.text('prop: 1,0,0,1'), findsOneWidget);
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

    testWidgets('shows the error of a getter that failed', (tester) async {
      await pumpSection(tester, {
        'title': 'Player',
        'properties': [
          {
            'name': 'broken',
            'type': 'int',
            'error': 'Bad state: no',
            'editable': true,
          },
          _property('int', 3, editable: false),
        ],
      });

      expect(find.text('broken: Bad state: no'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('prop: 3'), findsOneWidget);
    });

    testWidgets('shows why the game rejects a value', (tester) async {
      await pumpProperty(
        tester,
        _property('int', 3),
        onChanged: (_, _) async {
          throw const InspectorPropertyException('Expected an even number');
        },
      );

      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();

      expect(find.text('Expected an even number'), findsOneWidget);
    });

    testWidgets('goes back to the value of the game after an edit', (
      tester,
    ) async {
      String fieldText() => tester
          .widget<TextField>(find.byType(TextField).first)
          .controller!
          .text;

      for (final isRejected in [false, true]) {
        for (final (type, value, text) in [
          ('int', 3, '3'),
          ('double', 3.0, '3.0'),
          ('vector2', [3.0, 4.0], '3.0'),
        ]) {
          await tester.pumpWidget(const SizedBox());
          await pumpProperty(
            tester,
            _property(type, value),
            onChanged: (_, _) async {
              if (isRejected) {
                throw Exception('rejected');
              }
            },
          );

          await tester.tap(find.byIcon(Icons.add).first);
          await tester.pumpAndSettle();
          expect(fieldText(), text);

          // The text isn't replaced while it is being edited.
          await tester.enterText(find.byType(TextField).first, '7');
          await tester.pumpAndSettle();
          expect(fieldText(), '7');

          FocusManager.instance.primaryFocus!.unfocus();
          await tester.pumpAndSettle();
          expect(fieldText(), text);
        }
      }
    });

    testWidgets('goes back to the text of the game if the field loses focus '
        'before the edit completes', (tester) async {
      final completer = Completer<void>();
      await pumpProperty(
        tester,
        _property('string', 'Ember'),
        onChanged: (_, _) => completer.future,
      );

      await tester.enterText(find.byType(TextField), 'Flame');
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pumpAndSettle();
      completer.complete();
      await tester.pumpAndSettle();

      expect(find.text('Ember'), findsOneWidget);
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
