// Checks RasterizerSvg.load, in flutter_tester. From this package's folder:
//   flutter test test/load_test.dart
//
// It reads the asset with the cache it's given, from a package if one is
// given, and imports it as RasterizerSvg.fromBytes does, with its gpu and
// maxSize.

import 'dart:convert';

import 'package:flame/cache.dart';
import 'package:flame_vector_rasterizer/flame_vector_rasterizer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// A 30 × 20 SVG.
final _bytes = Uint8List.fromList(
  utf8.encode(
    '<svg xmlns="http://www.w3.org/2000/svg" width="30" height="20"> '
    '<rect width="30" height="20" fill="#ff0000"/></svg>',
  ),
);

// A bundle with the SVG at each of [keys], which records the keys it's asked
// for.
class _Bundle(final List<String> keys) extends CachingAssetBundle {
  final loaded = <String>[];

  @override
  Future<ByteData> load(String key) async {
    loaded.add(key);
    if (!keys.contains(key)) {
      throw StateError('No asset $key');
    }
    return ByteData.sublistView(_bytes);
  }
}

void main() {
  test("it reads the asset from the cache it's given", () async {
    final bundle = _Bundle(['assets/a.svg']);
    final svg = await RasterizerSvg.load(
      'assets/a.svg',
      cache: AssetsCache(bundle: bundle),
    );
    addTearDown(svg.dispose);
    expect(bundle.loaded, ['assets/a.svg']);
    expect(svg.rect, const Rect.fromLTWH(0, 0, 30, 20));
    // For the mesh renderer by default, where it's supported.
    expect(
      svg.scene.backend,
      VectorRasterizer.of(VectorRasterizerBackend.mesh).backend,
    );
  });

  test("it reads the asset from the package it's given", () async {
    final bundle = _Bundle(['packages/p/assets/a.svg']);
    final svg = await RasterizerSvg.load(
      'assets/a.svg',
      cache: AssetsCache(bundle: bundle),
      package: 'p',
    );
    addTearDown(svg.dispose);
    expect(bundle.loaded, ['packages/p/assets/a.svg']);
  });

  test('it shares the cached asset with flame_svg, in either order', () async {
    // flame_svg's Svg.load reads the asset with readFile.
    final first = AssetsCache(bundle: _Bundle(['assets/a.svg']));
    await first.readFile('assets/a.svg');
    final svg = await RasterizerSvg.load('assets/a.svg', cache: first);
    addTearDown(svg.dispose);
    expect(svg.rect, const Rect.fromLTWH(0, 0, 30, 20));
    final second = AssetsCache(bundle: _Bundle(['assets/a.svg']));
    final other = await RasterizerSvg.load('assets/a.svg', cache: second);
    addTearDown(other.dispose);
    expect(await second.readFile('assets/a.svg'), utf8.decode(_bytes));
  });

  test('it imports the SVG for its gpu, with its maxSize', () async {
    final cache = AssetsCache(bundle: _Bundle(['assets/a.svg']));
    final svg = await RasterizerSvg.load(
      'assets/a.svg',
      cache: cache,
      gpu: VectorRasterizerBackend.gpu,
    );
    addTearDown(svg.dispose);
    expect(
      svg.scene.backend,
      VectorRasterizer.of(VectorRasterizerBackend.gpu).backend,
    );
    // The mesh renderer rejects a maxSize that isn't positive, wherever it's
    // supported or not.
    await expectLater(
      RasterizerSvg.load('assets/a.svg', cache: cache, maxSize: -1),
      throwsArgumentError,
    );
  });
}
