import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame_vector_rasterizer/src/color_transform_effects.dart';
import 'package:flame_vector_rasterizer/src/has_vector_rasterizer.dart';
import 'package:flame_vector_rasterizer/src/internal.dart';
import 'package:flame_vector_rasterizer/src/rasterizer_svg.dart';
import 'package:flame_vector_rasterizer/src/rasterizer_svg_component.dart';
import 'package:flame_vector_rasterizer/src/shared_scenes.dart';
import 'package:flutter/foundation.dart';
import 'package:vector_rasterizer/vector_rasterizer.dart';

/// A Flame [PathComponent] that draws with vector_rasterizer in a game with
/// [HasVectorRasterizer].
///
/// Its paint layers draw like an SVG's paths, and its [paint] applies over
/// them, as a [RasterizerSvgComponent]'s paint does over its SVG. Unlike a
/// [PathComponent], it draws its [paint] even when it has paint layers:
/// - Opacity, `tint`, [ColorEffect] and [HueEffect] fade and filter each
///   layer. Components that differ only in those share imports and runs.
/// - The paint's other fields apply to the whole component, and start a new
///   run.
/// - Without paint layers, the paint's RGB color, style and stroke draw the
///   path. Setting another RGB imports the path again, so tint the component
///   to animate its color.
///
/// Its first draw imports the path for the game's renderer, which flattens
/// it once for [maxSize], so the path must not change. Changing a paint
/// layer or [glow] imports the path again. Components made with the same
/// [Path] object share an import if their [maxSize], [glow] and paint layers
/// match: make all the components of one shape from one path, and size them
/// with [scale].
///
/// Fade it with an [OpacityEffect] on the component, not on
/// `opacityProviderOfList()`. Its [paint] must not also be one of its paint
/// layers.
///
/// It draws with [Canvas.drawPath] instead, which ends the run, for layers
/// that the GPU renderers can't draw ([VectorRasterizerScene.canDraw]), and
/// into canvases other than the game's, such as a `Snapshot`'s.
class RasterizerPathComponent({
  required super.path,
  super.sampling,
  super.tolerance,
  super.filter,
  super.polygons,
  double? maxSize,
  VectorRasterizerGlow? glow,
  super.position,
  super.scale,
  super.angle,
  super.anchor,
  super.children,
  super.priority,
  super.key,
  super.paint,
  super.paintLayers,
  super.isSolid,
}) extends PathComponent with ColorTransformEffects {
  /// Creates a component that draws [path].
  ///
  /// To share the cost of sampling one path, pass each of its components the
  /// same `polygons` from `path.toPolygons()` (see [PathComponent.new]).
  ///
  /// Throws [ArgumentError] if [maxSize] isn't a positive finite number.
  this {
    if (!(this.maxSize > 0) || !this.maxSize.isFinite) {
      throw ArgumentError.value(
        this.maxSize,
        'maxSize',
        'Not a positive finite number',
      );
    }
    onReleaseScenes(this, _releaseAll);
  }

  /// The largest size, in device pixels, at which the game draws the path's
  /// longer side: that side times the component's scale, the camera's
  /// largest zoom and the device pixel ratio.
  ///
  /// It defaults to [RasterizerSvg.defaultMaxSize]. See
  /// [RasterizerSvg.fromBytes].
  final double maxSize = maxSize ?? RasterizerSvg.defaultMaxSize;

  /// The neon glow around the path (see [VectorRasterizerGlow]).
  ///
  /// Only the mesh renderer draws it. The component's opacity and tint apply
  /// to it.
  VectorRasterizerGlow? glow = glow;

  // The path it was made with, whose import it shares, and that path's top
  // left. PathComponent moves [path] to the origin, so the component draws
  // the import shifted back by that top left.
  final Path _source = path;
  final Offset _topLeft = path.getBounds().topLeft;

  // The game's GPU renderer, once the component is mounted in a game with
  // HasVectorRasterizer.
  VectorRasterizerBackend? _gpu;

  SharedScene? _shared;

  // The fields of the paint layers of its import, or of its last failed
  // attempt to import. Without paint layers, it holds the fields of its paint
  // that draw as a layer's. Empty before it's first drawn.
  List<PaintFields> _fields = const [];

  // The glow and the backend at the time [_fields] were set.
  VectorRasterizerGlow? _glow;
  VectorRasterizerBackend? _backend;

  // Its game, if the game has HasVectorRasterizer, which frees the imports that
  // it retires.
  HasVectorRasterizer? _game;

  // Copies of its paint layers, which [_drawPaths] fades or filters, and the
  // fields they were copied from. A change to any layer makes new copies.
  List<Paint> _copies = const [];
  List<PaintFields> _copied = const [];

  // The paint of the canvas layer through which a color transform filters
  // the pixels of a paint layer that has its own filter.
  static final _filterLayer = Paint();

  /// For tests: the import it draws, or null before it's drawn into a game's
  /// canvas, or while a layer can't be imported.
  @visibleForTesting
  VectorRasterizerScene? get debugScene => _shared?.scene;

  @override
  void onMount() {
    super.onMount();
    final game = findGame();
    _game = game is HasVectorRasterizer ? game : null;
    _gpu = game is HasVectorRasterizer ? game.rasterizerGpu : null;
  }

  @override
  void render(Canvas canvas) {
    if (!renderShape) {
      return;
    }
    assert(
      !hasPaintLayers || !paintLayers.any((layer) => identical(layer, paint)),
      'A RasterizerPathComponent draws its paint over its paint layers, so '
      'its paint must not also be one of them',
    );
    if (canvas is VectorRasterizerCanvas || identical(canvas, unreadyCanvas)) {
      final scene = _currentScene(canvas);
      if (scene != null) {
        if (canvas is VectorRasterizerCanvas) {
          canvas.drawScene(
            scene,
            1,
            0,
            0,
            1,
            -_topLeft.dx,
            -_topLeft.dy,
            paint: paint,
          );
        }
        return;
      }
    }
    _drawPaths(canvas);
  }

  /// Draws the path with [Canvas.drawPath] in each paint layer, with [paint]
  /// applied over them as [RasterizerSvg.render] applies it.
  ///
  /// Without paint layers, it draws as a [PathComponent] does.
  void _drawPaths(Canvas canvas) {
    if (!hasPaintLayers) {
      super.render(canvas);
      return;
    }
    VectorRasterizerCanvas.drawWithPaint(canvas, paint, (opacity, transform) {
      final layers = paintLayers;
      if (opacity == 1 && transform == null) {
        for (final content in layers) {
          canvas.drawPath(path, content);
        }
        return;
      }
      final copies = _copiesOf(layers);
      for (var i = 0; i < layers.length; i++) {
        final content = layers[i];
        // A layer with its own filter keeps it. The transform's filter then
        // applies to the layer's pixels, through a canvas layer.
        final over = transform != null && content.colorFilter != null;
        final drawn = copies[i]
          ..color = content.color.withValues(alpha: content.color.a * opacity)
          ..colorFilter = over || transform == null
              ? content.colorFilter
              : transform.filter;
        if (over) {
          canvas.saveLayer(null, _filterLayer..colorFilter = transform.filter);
        }
        canvas.drawPath(path, drawn);
        if (over) {
          canvas.restore();
        }
      }
    }, bounds: _paintedBounds);
  }

  /// Returns the area that the paint layers paint, or null if a layer has a
  /// mask or image filter, whose extent dart:ui doesn't report.
  Rect? _paintedBounds() {
    final bounds = path.getBounds();
    var painted = bounds;
    for (final layer in paintLayers) {
      if (layer.maskFilter != null || layer.imageFilter != null) {
        return null;
      }
      if (layer.style == PaintingStyle.stroke) {
        painted = painted.expandToInclude(
          VectorRasterizerCanvas.paintedBoundsOf(bounds, layer),
        );
      }
    }
    return painted;
  }

  /// Returns copies of [layers], made again if any layer changed since the
  /// last copy.
  List<Paint> _copiesOf(List<Paint> layers) {
    var changed = _copied.length != layers.length;
    for (var i = 0; i < layers.length && !changed; i++) {
      changed = !_copied[i].matches(layers[i]);
    }
    if (changed) {
      _copies = [for (final layer in layers) Paint.from(layer)];
      _copied = [for (final layer in layers) PaintFields(layer)];
    }
    return _copies;
  }

  /// Returns the import to draw into [canvas], and imports the path again if
  /// the paint layers, [glow] or backend (see [backendFor]) changed.
  ///
  /// Returns null outside a game with [HasVectorRasterizer], or if a layer
  /// can't be imported.
  VectorRasterizerScene? _currentScene(Canvas canvas) {
    final gpu = _gpu;
    if (gpu == null) {
      return null;
    }
    final backend = backendFor(gpu, canvas);
    final layers = hasPaintLayers ? paintLayers : null;
    final count = layers?.length ?? 1;
    var changed =
        _fields.length != count || glow != _glow || backend != _backend;
    for (var i = 0; i < count && !changed; i++) {
      final fields = _fields[i];
      changed =
          fields.layerOnly != (layers == null) ||
          !fields.matches(layers?[i] ?? paint);
    }
    if (changed) {
      // Set first, so that it doesn't retry a failed import every frame.
      _fields = layers == null
          ? [PaintFields(paint, layerOnly: true)]
          : [for (final layer in layers) PaintFields(layer)];
      _glow = glow;
      _backend = backend;
      _release();
      final paints = layers == null
          ? [layerOf(paint)]
          : [for (final layer in layers) _filtered(layer)];
      if (paints.every(VectorRasterizerScene.canDraw)) {
        _shared = acquireScene(
          _source,
          gpu,
          backend,
          maxSize,
          glow,
          paints,
          () => VectorRasterizerScene.fromPaths(
            [for (final p in paints) (path: _source, paint: p)],
            backend: backend,
            maxSize: maxSize,
            glow: glow,
          ),
        );
      }
    }
    return _shared?.scene;
  }

  /// Returns [layer], or a copy that applies its
  /// [VectorRasterizerColorTransform] filter to its color instead.
  static Paint _filtered(Paint layer) {
    final filter = layer.colorFilter;
    final transform = filter == null
        ? null
        : VectorRasterizerColorTransform.of(filter);
    if (transform == null) {
      return layer;
    }
    return Paint.from(layer)
      ..colorFilter = null
      ..color = transform.apply(layer.color);
  }

  /// Stops using its import, and frees it if no other component uses it:
  /// right away if [now], or else at the game's next update.
  void _release({bool now = false}) {
    final shared = _shared;
    if (shared == null) {
      return;
    }
    _shared = null;
    final scene = releaseScene(_source, shared);
    if (scene == null) {
      return;
    }
    final game = _game;
    if (now || game == null) {
      scene.dispose();
    } else {
      retireScene(game, scene);
    }
  }

  /// Stops using its import, and frees it right away if no other component
  /// uses it. A later draw imports the path again.
  ///
  /// `releaseRemoved`, `releaseScenes` and [onRemove] call it outside a
  /// frame.
  void _releaseAll() {
    _release(now: true);
    _fields = const [];
  }

  // In a game with HasVectorRasterizer, it keeps its import until the end of
  // the game's update, in case it's added again, as when it's moved to another
  // parent.
  @override
  void onRemove() {
    final game = findGame();
    if (game is HasVectorRasterizer) {
      releaseLater(game, this);
    } else {
      _releaseAll();
    }
    super.onRemove();
  }
}
