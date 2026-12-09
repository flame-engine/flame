import 'dart:convert';
import 'dart:ui';

import 'package:flame/cache.dart';
import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flame_vector_rasterizer/src/has_vector_rasterizer.dart'
    show HasVectorRasterizer;
import 'package:flame_vector_rasterizer/src/internal.dart';
import 'package:flame_vector_rasterizer/src/svg_hitbox.dart';
import 'package:flutter/foundation.dart';
import 'package:vector_rasterizer/vector_rasterizer.dart';

/// An SVG that any number of components can draw with vector_rasterizer in a
/// game with [HasVectorRasterizer].
///
/// [load] and [RasterizerSvg.fromBytes] import the SVG: they make its [scene]
/// for the GPU renderer `gpu` when that renderer is supported, or else for the
/// canvas renderer ([VectorRasterizerBackendState.backend]). The game's
/// [HasVectorRasterizer.rasterizerGpu] should be `gpu` (see [render]).
///
/// The SVG also keeps its bytes, so that it can parse its paths for dart:ui
/// if it's drawn into a picture of its own, or by a game whose renderer is
/// the canvas renderer after all (see [render]).
class RasterizerSvg._(
  final Uint8List _bytes,

  /// The SVG imported for the renderer, which [render] draws.
  final VectorRasterizerScene scene,
) {
  /// Creates an SVG from [bytes], imported for the GPU renderer [gpu] (the
  /// mesh renderer by default) when that renderer is supported.
  ///
  /// Throws [ArgumentError] if the bytes can't be parsed, or if [maxSize]
  /// isn't positive for the mesh renderer.
  ///
  /// For the mesh renderer, [maxSize] is the largest size, in device pixels, at
  /// which the game draws the SVG's longer side. The mesh renderer flattens the
  /// curves for that size, to within 1/4 of a pixel. When the SVG is drawn
  /// larger, the segments of its curves start to show. [maxSize] defaults to
  /// the view's longer side, which suits a full-screen SVG. Pass the largest
  /// size the game draws the SVG at, such as its component's longer side times
  /// the camera's largest zoom and the device pixel ratio. The mesh renderer
  /// makes the triangles once for that size, and draws the same triangles at
  /// every size, with no level of detail. So a larger [maxSize] costs the GPU
  /// more wherever the game draws the SVG small.
  RasterizerSvg.fromBytes(
    Uint8List bytes, {
    VectorRasterizerBackend gpu = VectorRasterizerBackend.mesh,
    double? maxSize,
  }) : this._(
         bytes,
         VectorRasterizerScene.fromSvg(
           bytes,
           gpu: gpu,
           maxSize: maxSize ?? defaultMaxSize,
         ),
       );

  /// For tests: creates an SVG as [RasterizerSvg.fromBytes] does, imported
  /// for [backend].
  @visibleForTesting
  RasterizerSvg.debugFromBytes(
    Uint8List bytes,
    VectorRasterizerBackend backend, {
    double? maxSize,
  }) : this._(
         bytes,
         VectorRasterizerScene.fromSvg(
           bytes,
           backend: backend,
           maxSize: maxSize ?? defaultMaxSize,
         ),
       );

  /// The default `maxSize` of [RasterizerSvg.fromBytes], in device pixels.
  ///
  /// It's the implicit view's longer side when the SVG is loaded, or 2048 if
  /// there's no view or its size is empty.
  static double get defaultMaxSize {
    final size = PlatformDispatcher.instance.implicitView?.physicalSize;
    if (size == null || size.isEmpty) {
      return 2048;
    }
    return size.width > size.height ? size.width : size.height;
  }

  /// Loads an SVG asset with [cache], which defaults to [Flame.assets].
  ///
  /// [fileName] is the asset's full path, such as `assets/coin.svg`, and
  /// [package] is the package that holds it, if any, as for
  /// [AssetsCache.readFile]. [gpu] and [maxSize] are as for
  /// [RasterizerSvg.fromBytes].
  ///
  /// It reads the asset as text, as flame_svg does, so that both can load it
  /// through one cache.
  static Future<RasterizerSvg> load(
    String fileName, {
    AssetsCache? cache,
    String? package,
    VectorRasterizerBackend gpu = VectorRasterizerBackend.mesh,
    double? maxSize,
  }) async => RasterizerSvg.fromBytes(
    utf8.encode(
      await (cache ?? Flame.assets).readFile(fileName, package: package),
    ),
    gpu: gpu,
    maxSize: maxSize,
  );

  /// The SVG's outline, for hitboxes such as [SvgHitbox].
  ///
  /// The first time it's read, it parses the SVG's paths in Dart, whatever
  /// [scene]'s backend is.
  late final SvgOutline outline = SvgOutline.fromSvg(_bytes);

  // The SVG imported for the canvas renderer when [scene] is for another
  // renderer. It's made the first time the SVG is drawn into a picture of its
  // own or into a canvas renderer's frame, and is null if that import failed.
  VectorRasterizerScene? _paths;
  bool _parsedPaths = false;

  /// The rectangle that [render] fits to the drawn size, in the SVG's
  /// coordinates.
  ///
  /// It's [scene]'s [VectorRasterizerSceneRect.rect]: the SVG's viewBox, or
  /// else its width and height, or else its paths' bounds.
  final Rect rect = scene.rect;

  /// The SVG's size, which is [rect]'s size.
  ///
  /// Everything that reads it shares this one vector, so don't change it.
  late final Vector2 size = Vector2(rect.width, rect.height);

  /// Draws the SVG with its [rect] stretched from (0, 0) to [drawnSize], in
  /// [canvas]'s current coordinates.
  ///
  /// The alpha of [overridePaint] fades each path. Its other fields apply to
  /// the SVG as a whole, as to a sprite (see
  /// [VectorRasterizerCanvas.drawScene]).
  ///
  /// Drawn into a game's [VectorRasterizerCanvas], the SVG becomes part of the
  /// renderer's frame. Drawn into any other canvas, such as the picture of a
  /// `Snapshot`, a camera post process or a Flame `Layer`, it draws its paths
  /// with dart:ui as vector_rasterizer's canvas renderer does, inside a canvas
  /// layer that applies the paint's other fields. In the game's own canvas,
  /// before the game's renderer is ready, the SVG draws nothing.
  ///
  /// Unless [scene] is for the canvas renderer, those other canvases need an
  /// import of the SVG for the canvas renderer. So does a game whose renderer
  /// is the canvas renderer after all, such as after its GPU renderer timed
  /// out while compiling its shaders. The first draw that needs that import
  /// makes it, which parses the SVG's paths in Dart.
  ///
  /// A game whose renderer is another GPU renderer than [scene]'s, or a GPU
  /// renderer when [scene] is for the canvas renderer, can't draw [scene]. The
  /// SVG then draws its paths with dart:ui, which ends the run, and warns once
  /// in debug builds.
  void render(Canvas canvas, Vector2 drawnSize, {Paint? overridePaint}) {
    final r = rect;
    if (r.isEmpty) {
      return;
    }
    final sx = drawnSize.x / r.width;
    final sy = drawnSize.y / r.height;
    if (canvas is! VectorRasterizerCanvas) {
      if (!identical(canvas, unreadyCanvas)) {
        _drawPaths(canvas, sx, sy, overridePaint);
      }
      return;
    }
    final drawn = canvas.backend == VectorRasterizerBackend.canvas
        ? _pathScene()
        : scene;
    if (drawn == null) {
      return;
    }
    if (drawn.backend != canvas.backend) {
      _warnOfBackend(canvas.backend);
      _drawPaths(canvas, sx, sy, overridePaint);
      return;
    }
    canvas.drawScene(
      drawn,
      sx,
      0,
      0,
      sy,
      -r.left * sx,
      -r.top * sy,
      paint: overridePaint,
    );
  }

  bool _warnedOfBackend = false;

  void _warnOfBackend(VectorRasterizerBackend backend) {
    // Not in release builds, whose users can't act on it.
    if (_warnedOfBackend || kReleaseMode) {
      return;
    }
    _warnedOfBackend = true;
    debugPrint(
      'flame_vector_rasterizer: a RasterizerSvg imported for the '
      '${scene.backend.name} renderer is drawn by a game whose renderer is '
      '${backend.name}, so it draws its paths with dart:ui; load it with the '
      "game's rasterizerGpu",
    );
  }

  /// Draws the SVG's paths into [canvas], with its [rect] scaled by [sx] and
  /// [sy] from (0, 0), and with [paint] as [render] describes.
  void _drawPaths(Canvas canvas, double sx, double sy, Paint? paint) {
    // Skip parsing for a paint that draws nothing.
    if (!((paint?.color.a ?? 1) > 0)) {
      return;
    }
    final paths = _pathScene();
    if (paths == null) {
      return;
    }
    VectorRasterizerCanvas.drawWithPaint(
      canvas,
      paint,
      (opacity, colorTransform) {
        canvas
          ..save()
          ..scale(sx, sy)
          ..translate(-rect.left, -rect.top);
        paths.drawPaths(
          canvas,
          opacity: opacity,
          colorTransform: colorTransform,
        );
        canvas.restore();
      },
      bounds: () {
        // Where the paths paint, moved as they're drawn.
        final p = paths.paintedBounds;
        return Rect.fromPoints(
          Offset((p.left - rect.left) * sx, (p.top - rect.top) * sy),
          Offset((p.right - rect.left) * sx, (p.bottom - rect.top) * sy),
        );
      },
    );
  }

  /// Returns the SVG imported for the canvas renderer: [scene] if it's for
  /// that renderer, or else an import made on the first call. Returns null if
  /// that import failed.
  VectorRasterizerScene? _pathScene() {
    if (scene.backend == VectorRasterizerBackend.canvas) {
      return scene;
    }
    if (!_parsedPaths) {
      _parsedPaths = true;
      try {
        _paths = VectorRasterizerScene.fromSvg(
          _bytes,
          backend: VectorRasterizerBackend.canvas,
        );
      } on ArgumentError catch (e) {
        // Not in release builds, whose users can't act on it.
        if (!kReleaseMode) {
          debugPrint(
            'flame_vector_rasterizer: a RasterizerSvg drawn with dart:ui, as '
            "into a snapshot's or a post process's canvas or by the canvas "
            "renderer, couldn't be parsed for dart:ui, so it isn't drawn "
            'there: $e',
          );
        }
      }
    }
    return _paths;
  }

  /// Frees the SVG's memory. Don't draw it afterwards.
  ///
  /// Call it outside the game's render, such as from an update or an
  /// `onRemove`. Never call it between drawing the SVG and rendering its
  /// frame, which still reads it (see [VectorRasterizerScene.dispose]).
  void dispose() {
    scene.dispose();
    _paths?.dispose();
    _paths = null;
  }
}
