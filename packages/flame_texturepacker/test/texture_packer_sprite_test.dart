import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame_texturepacker/flame_texturepacker.dart';
import 'package:flame_texturepacker/src/model/page.dart';
import 'package:flame_texturepacker/src/model/region.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TexturePackerSprite', () {
    for (final rotate in [false, true]) {
      final description = rotate ? 'rotated' : 'not rotated';

      test(
        'bleed expands a sprite that is $description in the atlas',
        () async {
          final sprite = _createSprite(rotate: rotate);

          expect(
            await _drawnBounds(sprite),
            const Rect.fromLTWH(20, 20, 16, 16),
          );
          expect(
            await _drawnBounds(sprite, bleed: 2),
            const Rect.fromLTWH(18, 18, 20, 20),
          );
        },
      );
    }
  });
}

const _spriteSize = 16;

TexturePackerSprite _createSprite({required bool rotate}) {
  final recorder = PictureRecorder();
  Canvas(recorder).drawColor(const Color(0xFFFFFFFF), BlendMode.src);
  final page = Page()
    ..textureFile = 'sprite.png'
    ..texture = recorder.endRecording().toImageSync(_spriteSize, _spriteSize);
  return TexturePackerSprite(
    Region(
      page: page,
      name: 'sprite',
      width: _spriteSize.toDouble(),
      height: _spriteSize.toDouble(),
      degrees: rotate ? 90 : 0,
      rotate: rotate,
    ),
  );
}

/// The bounds of the pixels that [sprite] draws when it is rendered at
/// (20, 20).
Future<Rect> _drawnBounds(TexturePackerSprite sprite, {double? bleed}) async {
  const imageSize = 64;
  final recorder = PictureRecorder();
  sprite.render(Canvas(recorder), position: Vector2.all(20), bleed: bleed);
  final image = recorder.endRecording().toImageSync(imageSize, imageSize);
  final pixels = (await image.toByteData())!;
  var bounds = Rect.zero;
  for (var y = 0; y < imageSize; y++) {
    for (var x = 0; x < imageSize; x++) {
      if (pixels.getUint8((y * imageSize + x) * 4 + 3) > 128) {
        final pixel = Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1);
        bounds = bounds.isEmpty ? pixel : bounds.expandToInclude(pixel);
      }
    }
  }
  return bounds;
}
