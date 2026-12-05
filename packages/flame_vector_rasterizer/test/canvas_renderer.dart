import 'package:flame_vector_rasterizer/flame_vector_rasterizer.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_test/flutter_test.dart';

/// Makes the current test's games use the canvas renderer, even where the
/// mesh renderer draws, as with `flutter test --enable-impeller
/// --enable-flutter-gpu`.
void useCanvasRenderer() {
  VectorRasterizer.forceCanvas = true;
  addTearDown(() => VectorRasterizer.forceCanvas = false);
}

/// A test's `skip` for importing SVGs for [backend]: on the web, without
/// dart:ffi, only the canvas renderer's import works.
Object skipImportOnWeb(VectorRasterizerBackend backend) =>
    kIsWeb && backend != VectorRasterizerBackend.canvas
    ? 'The web imports SVGs for the canvas renderer only'
    : false;
