import 'package:flame_studio/component_editor/widgets/widgets.dart';
import 'package:flame_studio/repositories/repositories.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group(CornerRadiusEditor, () {
    testWidgets('edits the corner radius', (tester) async {
      final changes = <ComponentCornerRadius>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CornerRadiusEditor(
              value: ComponentCornerRadius.zero,
              onChanged: changes.add,
            ),
          ),
        ),
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'Corner radius'),
        '8',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);

      expect(changes, equals([const ComponentCornerRadius(radius: 8)]));
    });
  });
}
