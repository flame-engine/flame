import 'dart:ui' as ui;

import 'package:flame/cache.dart';
import 'package:flame/flame.dart';
import 'package:flame/src/extensions/vector2.dart';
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

  group('NineTileBoxWidget', () {
    testWidgets('has no FutureBuilder when passed an animation', (
      tester,
    ) async {
      await tester.pumpWidget(
        NineTileBoxWidget(
          image: image,
          tileSize: 10,
          destTileSize: 10,
        ),
      );

      final futureBuilderFinder = find.byType(FutureBuilder);
      final nineTileBoxWidgetFinder = find.byType(NineTileBoxWidget);

      expect(futureBuilderFinder, findsNothing);
      expect(nineTileBoxWidgetFinder, findsOneWidget);
    });

    testWidgets(
      'has FutureBuilder and LoadingWidget when passed an asset path',
      (tester) async {
        const imagePath = 'test_path';
        Flame.images.add(imagePath, image);

        await tester.pumpWidget(
          NineTileBoxWidget.asset(
            path: imagePath,
            tileSize: 10,
            destTileSize: 10,
            loadingBuilder: (_) => const LoadingWidget(),
          ),
        );

        final futureBuilderFinder = find.byType(FutureBuilder<ui.Image>);
        final nineTileBoxWidgetFinder = find.byType(InternalNineTileBox);
        final loadingWidgetFinder = find.byType(LoadingWidget);

        expect(futureBuilderFinder, findsOneWidget);
        expect(loadingWidgetFinder, findsOneWidget);
        expect(nineTileBoxWidgetFinder, findsNothing);

        /// loading to be removed
        await tester.pump();

        expect(futureBuilderFinder, findsOneWidget);
        expect(loadingWidgetFinder, findsNothing);
        expect(nineTileBoxWidgetFinder, findsOneWidget);
      },
    );

    testWidgets(
      'resolves the path relative to package when one is given',
      (tester) async {
        const imagePath = 'nine_tile_box_package_path';
        final packagedImage = await generateImage(100, 102);
        final images = Images()
          ..add('packages/my_package/$imagePath', packagedImage);

        await tester.pumpWidget(
          NineTileBoxWidget.asset(
            path: imagePath,
            tileSize: 10,
            destTileSize: 10,
            images: images,
            package: 'my_package',
          ),
        );

        await tester.pumpAndSettle();

        final internalWidget = tester.widget<InternalNineTileBox>(
          find.byType(InternalNineTileBox),
        );

        expect(internalWidget.image, packagedImage);
      },
    );

    testWidgets('passes the sprite src position and size to the box', (
      tester,
    ) async {
      final spritesheet = await generateImage(100, 100);

      await tester.pumpWidget(
        NineTileBoxWidget(
          image: spritesheet,
          tileSize: 16,
          destTileSize: 16,
          srcPosition: Vector2(16, 16),
          srcSize: Vector2(48, 48),
        ),
      );

      final internalWidget = tester.widget<InternalNineTileBox>(
        find.byType(InternalNineTileBox),
      );

      expect(internalWidget.srcPosition, Vector2(16, 16));
      expect(internalWidget.srcSize, Vector2(48, 48));
    });

    group('when the nine tile box changes', () {
      testWidgets('updates the widget', (tester) async {
        const imagePath = 'test_path_2';
        const imagePath2 = 'test_path_3';

        final image = await generateImage(100, 100);
        final image2 = await generateImage(100, 102);

        Flame.images.add(imagePath, image);
        Flame.images.add(imagePath2, image2);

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
                        NineTileBoxWidget.asset(
                          path: flag ? imagePath2 : imagePath,
                          tileSize: 10,
                          destTileSize: 10,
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

        var internalWidget = tester.widget<InternalNineTileBox>(
          find.byType(InternalNineTileBox),
        );

        expect(internalWidget.image, image);

        await tester.tap(find.byType(ElevatedButton));
        await tester.pumpAndSettle();

        internalWidget = tester.widget<InternalNineTileBox>(
          find.byType(InternalNineTileBox),
        );

        expect(internalWidget.image, image2);
      });
    });
  });
}
