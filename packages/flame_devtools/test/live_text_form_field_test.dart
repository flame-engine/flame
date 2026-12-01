import 'dart:async';

import 'package:flame_devtools/material.dart';
import 'package:flame_devtools/widgets/live_text_form_field.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LiveTextFormField', () {
    Future<void> pumpField(
      WidgetTester tester, {
      required String value,
      Future<void> Function(String)? onChanged,
    }) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LiveTextFormField(
              value: value,
              onChanged: onChanged ?? (_) async {},
            ),
          ),
        ),
      );
    }

    String fieldText(WidgetTester tester) {
      return tester.widget<TextField>(find.byType(TextField)).controller!.text;
    }

    testWidgets('shows a new value', (tester) async {
      await pumpField(tester, value: 'Hello');
      await pumpField(tester, value: 'Bye');

      expect(fieldText(tester), 'Bye');
    });

    testWidgets('does not overwrite a value that is being edited', (
      tester,
    ) async {
      await pumpField(tester, value: 'Hello');
      await tester.enterText(find.byType(TextField), 'Edited');

      await pumpField(tester, value: 'Bye');

      expect(fieldText(tester), 'Edited');
    });

    testWidgets('sends only the latest edit after an edit in flight', (
      tester,
    ) async {
      final sent = <String>[];
      final completers = <Completer<void>>[];
      await pumpField(
        tester,
        value: '',
        onChanged: (text) {
          sent.add(text);
          final completer = Completer<void>();
          completers.add(completer);
          return completer.future;
        },
      );

      await tester.enterText(find.byType(TextField), 'a');
      await tester.enterText(find.byType(TextField), 'ab');
      await tester.enterText(find.byType(TextField), 'abc');
      expect(sent, ['a']);

      completers.last.complete();
      await tester.pump();
      expect(sent, ['a', 'abc']);

      completers.last.complete();
      await tester.pump();
      expect(sent, ['a', 'abc']);
    });

    testWidgets('shows an error when an edit fails', (tester) async {
      await pumpField(
        tester,
        value: 'Hello',
        onChanged: (_) async => throw StateError('Removed'),
      );

      await tester.enterText(find.byType(TextField), 'Bye');
      await tester.pump();

      expect(find.text('Could not set the text'), findsOneWidget);
    });
  });
}
