import 'package:flame/cache.dart';
import 'package:flame/flame.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fixtures/fixture_reader.dart';

class _MockAssetBundle() extends Mock implements AssetBundle;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AssetsCache', () {
    test('readFile', () async {
      final assetsCache = AssetsCache();
      final fileName = fixture('test_text_file.txt').path;
      final file = await assetsCache.readFile(fileName);
      expect(file, isA<String>());

      expect(
        () => assetsCache.readBinaryFile(fixture('test_text_file.txt').path),
        failsAssert('"$fileName" was previously loaded as a text file'),
      );
    });

    test('readJson', () async {
      final assetsCache = AssetsCache();
      final file = await assetsCache.readJson(fixture('chopper.json').path);
      expect(file, isA<Map<String, dynamic>>());
    });

    test('readBinaryFile', () async {
      final assetsCache = AssetsCache();
      final fileName = fixture('cave_ace.fa').path;
      final file = await assetsCache.readBinaryFile(fileName);
      expect(file, isA<Uint8List>());

      expect(
        () => assetsCache.readFile(fixture('cave_ace.fa').path),
        failsAssert('"$fileName" was previously loaded as a binary file'),
      );
    });

    test('readBinaryFile reads only the bytes in the bundle view', () async {
      final bundle = _MockAssetBundle();
      final buffer = Uint8List.fromList([0, 1, 2, 3, 4]);
      when(() => bundle.load('assets/bytes')).thenAnswer(
        (_) async => ByteData.sublistView(buffer, 1, 4),
      );
      final cache = AssetsCache(bundle: bundle);

      expect(await cache.readBinaryFile('assets/bytes'), [1, 2, 3]);
    });

    test('clear', () async {
      final assetsCache = AssetsCache();

      final fileName = fixture('test_text_file.txt').path;
      final file = await assetsCache.readFile(fileName);
      expect(file, isA<String>());

      assetsCache.clear(fileName);
      expect(assetsCache.cacheCount, equals(0));
    });

    test('clearCache', () async {
      final assetsCache = AssetsCache();

      final fileName = fixture('test_text_file.txt').path;
      final file = await assetsCache.readFile(fileName);
      expect(file, isA<String>());

      assetsCache.clearCache();
      expect(assetsCache.cacheCount, equals(0));
    });

    testWithFlameGame(
      'Game.assets is same as Flame.assets',
      (game) async {
        expect(game.assets, equals(Flame.assets));
      },
    );

    test('bundle can be overridden', () async {
      final bundle = _MockAssetBundle();
      when(() => bundle.loadString(any())).thenAnswer((_) async => 'Two ducks');

      final cache = AssetsCache(bundle: bundle);

      final result = await cache.readFile('assets/duck_count');
      expect(result, equals('Two ducks'));
      verify(() => bundle.loadString('assets/duck_count')).called(1);
    });

    test('loads from a package', () async {
      final bundle = _MockAssetBundle();
      when(
        () => bundle.loadString(any()),
      ).thenAnswer((_) async => 'Three ducks');

      final cache = AssetsCache(bundle: bundle);

      final result = await cache.readFile(
        'assets/duck_count',
        package: 'my_pkg',
      );
      expect(result, equals('Three ducks'));
      verify(
        () => bundle.loadString('packages/my_pkg/assets/duck_count'),
      ).called(1);
    });

    group('fromCache', () {
      test('returns cached string asset', () async {
        final assetsCache = AssetsCache();
        final fileName = fixture('test_text_file.txt').path;

        await assetsCache.readFile(fileName);

        final result = assetsCache.fromCache<String>(fileName);
        expect(
          result,
          equals(
            'This is sample text file for AssetsCache Unit testing.',
          ),
        );
      });

      test('returns cached binary asset', () async {
        final assetsCache = AssetsCache();
        final fileName = fixture('cave_ace.fa').path;

        await assetsCache.readBinaryFile(fileName);
        final result = assetsCache.fromCache<Uint8List>(fileName);
        expect(result, isA<Uint8List>());
      });

      test('returns cached json asset', () async {
        final assetsCache = AssetsCache();
        final fileName = fixture('chopper.json').path;
        final file = await assetsCache.readJson(fileName);
        expect(file, isA<Map<String, dynamic>>());

        await assetsCache.readJson(fileName);
        final result = assetsCache.fromCache<Map<String, dynamic>>(fileName);
        expect(result, isA<Map<String, dynamic>>());
      });

      test('throws assertion when asset not in cache', () {
        final assetsCache = AssetsCache();

        expect(
          () => assetsCache.fromCache<String>('nonexistent.txt'),
          throwsA(isA<AssertionError>()),
        );
      });
    });
  });
}
