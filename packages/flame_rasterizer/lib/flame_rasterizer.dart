/// Flame components that draw paths, polygons and SVGs with rasterizer_gpu.
///
/// A game with [HasRasterizer] draws its [RasterizerSvg]s, such as those of
/// [RasterizerSvgComponent]s, with rasterizer_gpu's mesh renderer. The mesh
/// renderer imports each SVG once, at load, into triangles that stay in GPU
/// buffers. Each frame draws those triangles under the components'
/// transforms. [RasterizerPathComponent]s, which are Flame `PathComponent`s,
/// draw their paths the same way.
///
/// Vector content that the game draws consecutively, with nothing else in
/// between, forms a run (see [RasterizerCanvas]). The GPU renderers draw each
/// run as one image, at its place in the paint order. They render that image
/// at the device's resolution, with the camera's transform applied,
/// perspective included.
///
/// [HasRasterizer.rasterizerGpu] can pick rasterizer_gpu's atlas renderer
/// instead ([RasterizerBackend.gpu]), which rasterizes the SVGs into an atlas
/// each frame. When the chosen GPU renderer isn't supported
/// ([RasterizerGpu.of]), or when [RasterizerGpu.forceCanvas] is set,
/// rasterizer_gpu's canvas renderer draws instead. It draws each run's paths
/// straight into the game's canvas.
///
/// ```dart
/// class MyGame extends FlameGame with HasRasterizer {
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
/// @docImport 'package:flame_rasterizer/src/has_rasterizer.dart';
/// @docImport 'package:flame_rasterizer/src/rasterizer_path_component.dart';
/// @docImport 'package:flame_rasterizer/src/rasterizer_svg.dart';
/// @docImport 'package:flame_rasterizer/src/rasterizer_svg_component.dart';
/// @docImport 'package:rasterizer_gpu/rasterizer_gpu.dart';
library;

export 'package:rasterizer_gpu/rasterizer_gpu.dart'
    show
        RasterizerBackend,
        RasterizerCanvas,
        RasterizerColorTransform,
        RasterizerFrame,
        RasterizerGlow,
        RasterizerGpu,
        RasterizerGpuBackend,
        RasterizerPolygons,
        RasterizerRenderer,
        RasterizerRun,
        RasterizerScene,
        RasterizerSceneRect,
        RasterizerSupport,
        SvgOutline;

export 'src/color_transform_effects.dart';
export 'src/has_rasterizer.dart';
export 'src/rasterizer_path_component.dart' show RasterizerPathComponent;
export 'src/rasterizer_polygons_component.dart';
export 'src/rasterizer_svg.dart';
export 'src/rasterizer_svg_component.dart';
export 'src/rasterizer_widget_component.dart';
export 'src/svg_hitbox.dart';
