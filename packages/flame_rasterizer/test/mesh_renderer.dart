import 'package:flame_rasterizer/flame_rasterizer.dart';

/// Skips a test that needs the canvas renderer where the mesh renderer draws,
/// as with `flutter test --enable-impeller --enable-flutter-gpu`.
final Object? skipWithMesh =
    RasterizerGpu.of(RasterizerBackend.mesh).support ==
        RasterizerSupport.supported
    ? 'the mesh renderer draws here'
    : null;
