import 'package:flame_rasterizer/flame_rasterizer.dart';
import 'package:flutter_test/flutter_test.dart';

/// Makes the current test's games use the canvas renderer, even where the
/// mesh renderer draws, as with `flutter test --enable-impeller
/// --enable-flutter-gpu`.
void useCanvasRenderer() {
  RasterizerGpu.forceCanvas = true;
  addTearDown(() => RasterizerGpu.forceCanvas = false);
}
