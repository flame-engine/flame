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
/// [load] and [RasterizerSvg.fromBytes] import the SVG into a [scene] for a
/// GPU renderer, or for the canvas renderer if that GPU renderer isn't
/// supported. Load it for the game's [HasVectorRasterizer.rasterizerGpu].
///
/// The SVG also keeps its bytes, to draw its paths with dart:ui where [scene]
/// can't draw (see [render]).
class RasterizerSvg._(
  final Uint8List _bytes,

  /// The SVG imported for the renderer, which [render] draws.
  final VectorRasterizerScene scene,
) {
  /// Creates an SVG from [bytes], imported for the GPU renderer [gpu] (the
  /// mesh renderer by default) when that renderer is supported.
  ///
  /// [maxSize] is the largest size, in device pixels, at which the game draws
  /// the SVG's longer side: its component's longer side times the camera's
  /// largest zoom and the device pixel ratio. It defaults to
  /// [defaultMaxSize]. The mesh renderer flattens the curves once for that
  /// size. Drawn larger, the SVG shows the curves' segments. Drawn much
  /// smaller, it still costs the GPU all its triangles.
  ///
  /// Throws [ArgumentError] if the bytes can't be parsed, or if [maxSize]
  /// isn't positive for the mesh renderer.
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

  /// The default `maxSize` of [RasterizerSvg.fromBytes]: the view's longer
  /// side in device pixels, or 2048 without a view.
  static double get defaultMaxSize {
    final size = PlatformDispatcher.instance.implicitView?.physicalSize;
    if (size == null || size.isEmpty) {
      return 2048;
    }
    return size.width > size.height ? size.width : size.height;
  }

  /// Loads the SVG asset [fileName], such as `assets/coin.svg`, with [cache]
  /// ([Flame.assets] by default).
  ///
  /// [fileName] and [package] are as for [AssetsCache.readFile], and [gpu]
  /// and [maxSize] as for [RasterizerSvg.fromBytes]. It reads the asset as
  /// text, as flame_svg does, so that both share one cache entry.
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
  /// The first read parses the SVG's paths in Dart.
  late final SvgOutline outline = SvgOutline.fromSvg(_bytes);

  // The SVG imported for the canvas renderer when [scene] is for another
  // renderer. The first draw with dart:ui makes it. Null if that failed.
  VectorRasterizerScene? _paths;
  bool _parsedPaths = false;

  /// The rectangle that [render] stretches to the drawn size, in the SVG's
  /// coordinates: its viewBox, or else its width and height, or else its
  /// paths' bounds.
  final Rect rect = scene.rect;

  /// The size of [rect]. All readers share this vector, so don't change it.
  late final Vector2 size = Vector2(rect.width, rect.height);

  /// Draws the SVG with its [rect] stretched from (0, 0) to [drawnSize].
  ///
  /// The alpha of [overridePaint] fades each path. Its other fields apply to
  /// the whole SVG, as to a sprite (see [VectorRasterizerCanvas.drawScene]).
  ///
  /// - In a game's [VectorRasterizerCanvas], the SVG joins the current run.
  ///   Before the game's renderer is ready, it draws nothing.
  /// - With the canvas renderer, or in another canvas, such as a
  ///   `Snapshot`'s, it draws its paths with dart:ui. Unless [scene] is for
  ///   the canvas renderer, the first such draw parses the SVG in Dart.
  /// - If the game's GPU renderer can't draw [scene], it also draws its paths
  ///   with dart:ui, ends the run, and warns once in debug builds.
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
  /// Call it outside the game's render, such as in `update` or `onRemove`:
  /// a frame that drew the SVG reads it until it renders (see
  /// [VectorRasterizerScene.dispose]).
  void dispose() {
    scene.dispose();
    _paths?.dispose();
    _paths = null;
  }
}
