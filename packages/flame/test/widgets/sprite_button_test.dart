import 'dart:ui' as ui;

import 'package:flame/cache.dart';
import 'package:flame/flame.dart';
import 'package:flame/widgets.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'loading_widget.dart';

class _MockImages() extends Mock implements Images;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late final ui.Image image;
  setUpAll(() async {
    image = await generateImage();
  });

  group('SpriteButton', () {
    testWidgets('has no FutureBuilder when passed an animation', (
      tester,
    ) async {
      final sprite1 = Sprite(image);
      final sprite2 = Sprite(image);

      await tester.pumpWidget(
        SpriteButton(
          sprite: sprite1,
          pressedSprite: sprite2,
          onPressed: () {},
          width: 100,
          height: 100,
          label: const SizedBox(),
        ),
      );

      final futureBuilderFinder = find.byType(FutureBuilder);
      final nineTileBoxWidgetFinder = find.byType(SpriteButton);

      expect(futureBuilderFinder, findsNothing);
      expect(nineTileBoxWidgetFinder, findsOneWidget);
    });

    testWidgets(
      'has FutureBuilder and LoadingWidget when passed an asset path',
      (tester) async {
        const imagePath1 = 'test_path_1';
        const imagePath2 = 'test_path_2';

        final mockImageCache = _MockImages();

        when(() => mockImageCache.load(any())).thenAnswer(
          (_) => generateImage(),
        );

        when(() => mockImageCache.containsKey(any())).thenAnswer((_) => false);

        await tester.pumpWidget(
          SpriteButton.asset(
            path: imagePath1,
            pressedPath: imagePath2,
            onPressed: () {},
            width: 100,
            height: 100,
            label: const SizedBox(),
            loadingBuilder: (_) => const LoadingWidget(),
            images: mockImageCache,
          ),
        );

        final futureBuilderFinder = find.byType(FutureBuilder<List<Sprite>>);
        final internalButtonFinder = find.byType(InternalSpriteButton);
        final loadingWidgetFinder = find.byType(LoadingWidget);

        expect(futureBuilderFinder, findsOneWidget);
        expect(loadingWidgetFinder, findsOneWidget);
        expect(internalButtonFinder, findsNothing);

        /// loading to be removed
        await tester.pump();

        expect(futureBuilderFinder, findsOneWidget);
        expect(loadingWidgetFinder, findsNothing);
        expect(internalButtonFinder, findsOneWidget);
      },
    );

    testWidgets(
      'has no FutureBuilder or LoadingWidget when passed already '
      'loaded asset paths',
      (tester) async {
        const imagePath1 = 'test_path_1';
        const imagePath2 = 'test_path_2';
        Flame.images.add(imagePath1, image);
        Flame.images.add(imagePath2, image);

        await tester.pumpWidget(
          SpriteButton.asset(
            path: imagePath1,
            pressedPath: imagePath2,
            onPressed: () {},
            width: 100,
            height: 100,
            label: const SizedBox(),
            loadingBuilder: (_) => const LoadingWidget(),
          ),
        );

        final futureBuilderFinder = find.byType(FutureBuilder<List<Sprite>>);
        final internalButtonFinder = find.byType(InternalSpriteButton);
        final loadingWidgetFinder = find.byType(LoadingWidget);

        expect(futureBuilderFinder, findsNothing);
        expect(loadingWidgetFinder, findsNothing);
        expect(internalButtonFinder, findsOneWidget);

        /// loading to be removed
        await tester.pump();

        expect(futureBuilderFinder, findsNothing);
        expect(loadingWidgetFinder, findsNothing);
        expect(internalButtonFinder, findsOneWidget);
      },
    );

    testWidgets(
      'resolves the paths relative to package when one is given',
      (tester) async {
        const imagePath1 = 'sprite_button_package_path_1';
        const imagePath2 = 'sprite_button_package_path_2';
        final images = Images()
          ..add('packages/my_package/$imagePath1', image)
          ..add('packages/my_package/$imagePath2', image);

        await tester.pumpWidget(
          SpriteButton.asset(
            path: imagePath1,
            pressedPath: imagePath2,
            onPressed: () {},
            width: 100,
            height: 100,
            label: const SizedBox(),
            loadingBuilder: (_) => const LoadingWidget(),
            images: images,
            package: 'my_package',
          ),
        );

        expect(find.byType(FutureBuilder<List<Sprite>>), findsNothing);
        expect(find.byType(LoadingWidget), findsNothing);

        final internalButton = tester.widget<InternalSpriteButton>(
          find.byType(InternalSpriteButton),
        );

        expect(internalButton.sprite.image, image);
        expect(internalButton.pressedSprite.image, image);
      },
    );
    testWidgets(
      'forwards pressedInsets to InternalSpriteButton',
      (tester) async {
        const pressedInsets = EdgeInsets.only(top: 42);
        final sprite1 = Sprite(image);
        final sprite2 = Sprite(image);

        await tester.pumpWidget(
          SpriteButton(
            sprite: sprite1,
            pressedSprite: sprite2,
            onPressed: () {},
            width: 100,
            height: 100,
            label: const SizedBox(),
            pressedInsets: pressedInsets,
          ),
        );

        final internalButton = tester.widget<InternalSpriteButton>(
          find.byType(InternalSpriteButton),
        );

        expect(internalButton.pressedInsets, pressedInsets);
      },
    );
  });
}
