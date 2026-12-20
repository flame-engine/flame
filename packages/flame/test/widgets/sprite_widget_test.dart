import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flame/widgets.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'loading_widget.dart';

void main() {
  late final ui.Image image;
  setUpAll(() async {
    image = await generateImage();
  });

  group('SpriteWidget', () {
    testWidgets('has no FutureBuilder when passed an sprite', (tester) async {
      final sprite = Sprite(image);

      await tester.pumpWidget(SpriteWidget(sprite: sprite));

      final futureBuilderFinder = find.byType(FutureBuilder);
      final spriteWidgetFinder = find.byType(SpriteWidget);

      expect(futureBuilderFinder, findsNothing);
      expect(spriteWidgetFinder, findsOneWidget);
    });

    testWidgets(
      'has FutureBuilder and LoadingWidget when passed an asset path',
      (tester) async {
        const imagePath = 'test_path';
        Flame.images.add(imagePath, image);

        await tester.pumpWidget(
          SpriteWidget.asset(
            path: imagePath,
            loadingBuilder: (_) => const LoadingWidget(),
          ),
        );

        final futureBuilderFinder = find.byType(FutureBuilder<Sprite>);
        final spriteWidgetFinder = find.byType(InternalSpriteWidget);
        final loadingWidgetFinder = find.byType(LoadingWidget);

        expect(futureBuilderFinder, findsOneWidget);
        expect(loadingWidgetFinder, findsOneWidget);
        expect(spriteWidgetFinder, findsNothing);

        /// loading to be removed
        await tester.pump();

        expect(futureBuilderFinder, findsOneWidget);
        expect(loadingWidgetFinder, findsNothing);
        expect(spriteWidgetFinder, findsOneWidget);
      },
    );

    group('when the sprite changes', () {
      testWidgets('updates the sprite widget', (tester) async {
        const imagePath = 'test_path_2';
        Flame.images.add(imagePath, await generateImage(100, 100));

        var flag = false;
        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              return MaterialApp(
                home: Scaffold(
                  body: SizedBox(
                    height: 200,
                    width: 200,
                    child: Wrap(
                      children: [
                        ElevatedButton(
                          onPressed: () {
                            setState(() {
                              flag = !flag;
                            });
                          },
                          child: const Text('Change sprite'),
                        ),
                        SpriteWidget.asset(
                          path: imagePath,
                          srcPosition: flag ? Vector2(10, 10) : Vector2(0, 0),
                          loadingBuilder: (_) => const LoadingWidget(),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );

        await tester.pumpAndSettle();

        var internalSpriteWidgetFinder = tester.widget<InternalSpriteWidget>(
          find.byType(InternalSpriteWidget),
        );

        expect(internalSpriteWidgetFinder.sprite.srcPosition, Vector2(0, 0));

        await tester.tap(find.byType(ElevatedButton));
        await tester.pumpAndSettle();

        internalSpriteWidgetFinder = tester.widget<InternalSpriteWidget>(
          find.byType(InternalSpriteWidget),
        );

        expect(internalSpriteWidgetFinder.sprite.srcPosition, Vector2(10, 10));
      });
    });

    group('size parameter', () {
      testWidgets('when null, does not wrap in SizedBox', (tester) async {
        final sprite = Sprite(image);

        await tester.pumpWidget(SpriteWidget(sprite: sprite));
        await tester.pump();

        // Check that InternalSpriteWidget is not wrapped in a SizedBox
        final internalWidgetFinder = find.byType(InternalSpriteWidget);
        final sizedBoxAncestor = find.ancestor(
          of: internalWidgetFinder,
          matching: find.byType(SizedBox),
        );
        expect(sizedBoxAncestor, findsNothing);
      });

      testWidgets('when provided, wraps in SizedBox with correct size', (
        tester,
      ) async {
        final sprite = Sprite(image);
        const customSize = Size(100, 200);

        await tester.pumpWidget(
          SpriteWidget(
            sprite: sprite,
            size: customSize,
          ),
        );
        await tester.pump();

        // Find SizedBox that is an ancestor of InternalSpriteWidget
        final internalWidgetFinder = find.byType(InternalSpriteWidget);
        final sizedBoxFinder = find.ancestor(
          of: internalWidgetFinder,
          matching: find.byType(SizedBox),
        );
        expect(sizedBoxFinder, findsOneWidget);

        final sizedBox = tester.widget<SizedBox>(sizedBoxFinder);
        expect(sizedBox.width, customSize.width);
        expect(sizedBox.height, customSize.height);
      });

      testWidgets('asset constructor respects size parameter', (tester) async {
        const imagePath = 'test_path_size';
        Flame.images.add(imagePath, image);
        const customSize = Size(150, 250);

        await tester.pumpWidget(
          SpriteWidget.asset(
            path: imagePath,
            size: customSize,
          ),
        );

        await tester.pump();

        // Find SizedBox that is an ancestor of InternalSpriteWidget
        final internalWidgetFinder = find.byType(InternalSpriteWidget);
        final sizedBoxFinder = find.ancestor(
          of: internalWidgetFinder,
          matching: find.byType(SizedBox),
        );
        expect(sizedBoxFinder, findsOneWidget);

        final sizedBox = tester.widget<SizedBox>(sizedBoxFinder);
        expect(sizedBox.width, customSize.width);
        expect(sizedBox.height, customSize.height);
      });
    });
  });
}
