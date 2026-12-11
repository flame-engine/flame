/// Flame components that draw paths, polygons and SVGs with vector_rasterizer.
///
/// Add [HasVectorRasterizer] to the game, then draw [RasterizerSvg]s with
/// [RasterizerSvgComponent]s, and paths with [RasterizerPathComponent]s.
///
/// By default, the mesh renderer imports each SVG once into GPU triangles.
/// The GPU renderers draw each run of consecutive vector content as one image
/// (see [VectorRasterizerCanvas]), at the device's resolution. When the GPU
/// renderer isn't supported ([VectorRasterizer.of]), or
/// [VectorRasterizer.forceCanvas] is set, the canvas renderer draws instead.
///
/// ```dart
/// class MyGame extends FlameGame with HasVectorRasterizer {
///   @override
///   Future<void> onLoad() async {
///     final coin = await RasterizerSvg.load('assets/coin.svg');
///     world.addAll([
///       for (final p in positions)
///         RasterizerSvgComponent(
///           svg: coin,
///           position: p,
///           size: Vector2.all(64),
///         ),
///     ]);
///   }
/// }
/// ```
///
/// @docImport 'package:flame_vector_rasterizer/src/has_vector_rasterizer.dart';
/// @docImport 'package:flame_vector_rasterizer/src/rasterizer_path_component.dart';
/// @docImport 'package:flame_vector_rasterizer/src/rasterizer_svg.dart';
/// @docImport 'package:flame_vector_rasterizer/src/rasterizer_svg_component.dart';
/// @docImport 'package:vector_rasterizer/vector_rasterizer.dart';
library;

export 'package:vector_rasterizer/vector_rasterizer.dart'
    show
        SvgOutline,
        VectorRasterizer,
        VectorRasterizerBackend,
        VectorRasterizerBackendState,
        VectorRasterizerCanvas,
        VectorRasterizerColorTransform,
        VectorRasterizerFrame,
        VectorRasterizerGlow,
        VectorRasterizerPolygons,
        VectorRasterizerRenderer,
        VectorRasterizerRun,
        VectorRasterizerScene,
        VectorRasterizerSupport;

export 'src/color_transform_effects.dart';
export 'src/has_vector_rasterizer.dart';
export 'src/rasterizer_path_component.dart' show RasterizerPathComponent;
export 'src/rasterizer_polygons_component.dart';
export 'src/rasterizer_svg.dart';
export 'src/rasterizer_svg_component.dart';
export 'src/rasterizer_widget_component.dart';
export 'src/svg_hitbox.dart';
