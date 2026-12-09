import 'package:flame_studio/widgets/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yaru/yaru.dart';

import '../helpers/helpers.dart';

void main() {
  group(StudioTitleBar, () {
    Widget buildSubject() => const Scaffold(
      appBar: StudioTitleBar(title: Text('Title'), actions: [Text('Action')]),
    );

    testWidgets('shows the title and the actions', (tester) async {
      await tester.pumpApp(buildSubject());

      expect(find.text('Title'), findsOneWidget);
      expect(find.text('Action'), findsOneWidget);
    });

    testWidgets('has no back button on the first page', (tester) async {
      await tester.pumpApp(buildSubject());

      expect(find.byType(YaruBackButton), findsNothing);
    });

    testWidgets('goes back from pages that can be left', (tester) async {
      await tester.pumpApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => buildSubject())),
            child: const Text('Open'),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(YaruBackButton));
      await tester.pumpAndSettle();

      expect(find.text('Title'), findsNothing);
      expect(find.text('Open'), findsOneWidget);
    });

    testWidgets(
      'shows the window buttons on macOS too',
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
      (tester) async {
        await tester.pumpApp(buildSubject());
        await tester.pump();

        expect(find.byType(YaruWindowControl), findsWidgets);
      },
    );
  });
}
