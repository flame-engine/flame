import 'package:flame_studio/component_editor/widgets/widgets.dart';
import 'package:flame_studio/repositories/repositories.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yaru/yaru.dart';

import '../../helpers/helpers.dart';

void main() {
  group(ComponentTypeIcon, () {
    for (final type in ComponentType.values) {
      testWidgets('draws ${type.name} at the given size', (tester) async {
        await tester.pumpApp(Center(child: ComponentTypeIcon(type, size: 24)));

        expect(
          tester.getSize(find.byType(ComponentTypeIcon)),
          equals(const Size.square(24)),
        );
      });
    }

    testWidgets('uses the image icon for sprites', (tester) async {
      await tester.pumpApp(const ComponentTypeIcon(ComponentType.sprite));

      expect(find.byIcon(YaruIcons.image), findsOneWidget);
    });

    testWidgets('takes the size of the icon theme', (tester) async {
      await tester.pumpApp(
        const Center(
          child: IconTheme(
            data: IconThemeData(size: 32),
            child: ComponentTypeIcon(ComponentType.circle),
          ),
        ),
      );

      expect(
        tester.getSize(find.byType(ComponentTypeIcon)),
        equals(const Size.square(32)),
      );
    });
  });
}
