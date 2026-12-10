import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame_vector_rasterizer/src/color_transform_effects.dart';
import 'package:flame_vector_rasterizer/src/has_vector_rasterizer.dart';
import 'package:flame_vector_rasterizer/src/internal.dart';
import 'package:flame_vector_rasterizer/src/rasterizer_path_component.dart';
import 'package:flame_vector_rasterizer/src/rasterizer_svg.dart';
import 'package:flame_vector_rasterizer/src/shared_scenes.dart';
import 'package:flutter/foundation.dart';
import 'package:vector_rasterizer/vector_rasterizer.dart';

/// A [PositionComponent] that draws [VectorRasterizerPolygons] with
/// vector_rasterizer in a game with [HasVectorRasterizer].
///
/// Use it for shapes that change often, such as every frame, by setting
/// [polygons]: the GPU renderers draw polygons without flattening them, and
/// the component makes no hit-test polygons. Its size follows the polygons'
/// bounds.
///
/// It fills the polygons with the non-zero rule, and draws with its [paint]
/// as a [RasterizerPathComponent] without paint layers does. Effects such as
/// [OpacityEffect] and [ColorEffect] don't import the polygons again, but
/// setting another RGB color does.
///
/// It ignores [paintLayers]: for those, draw [VectorRasterizerPolygons.path]
/// with a [RasterizerPathComponent].
///
/// Components made with the same [polygons] share one import. Into canvases
/// other than the game's, it draws [VectorRasterizerPolygons.path] with
/// [Canvas.drawPath].
class RasterizerPolygonsComponent({
  required VectorRasterizerPolygons polygons,
  double? maxSize,
  VectorRasterizerGlow? glow,

  /// Whether the mesh renderer fills each polygon on its own. That's much
  /// faster for many polygons, but overlaps show through a fade (see
  /// [VectorRasterizerScene.fromPolygons]).
  final bool separate = false,
  Paint? paint,
  super.position,
  super.scale,
  super.angle,
  super.anchor,
  super.children,
  super.priority,
  super.key,
}) extends PositionComponent with HasPaint, ColorTransformEffects {
  /// Creates a component that draws [polygons] with [paint].
  ///
  /// Throws [ArgumentError] if [maxSize] isn't a positive finite number.
  this
    : super(
        size: Vector2(polygons.bounds.width, polygons.bounds.height),
      ) {
    if (!(this.maxSize > 0) || !this.maxSize.isFinite) {
      throw ArgumentError.value(
        this.maxSize,
        'maxSize',
        'Not a positive finite number',
      );
    }
    if (paint != null) {
      this.paint = paint;
    }
    onReleaseScenes(this, _releaseAll);
  }

  /// The largest size, in device pixels, at which the game draws the
  /// polygons' longer side (see [RasterizerPathComponent.maxSize]).
  final double maxSize = maxSize ?? RasterizerSvg.defaultMaxSize;

  /// The neon glow around the polygons (see [RasterizerPathComponent.glow]).
  VectorRasterizerGlow? glow = glow;

  /// The polygons it draws, which must not change.
  ///
  /// Setting other polygons resizes the component to their bounds, and
  /// imports them on the next draw.
  VectorRasterizerPolygons get polygons => _polygons;
  VectorRasterizerPolygons _polygons = polygons;

  set polygons(VectorRasterizerPolygons value) {
    if (identical(value, _polygons)) {
      return;
    }
    // Before _polygons changes, as it's the key of the import it shares.
    _release();
    _fields = null;
    _polygons = value;
    _topLeft = value.bounds.topLeft;
    size.setValues(value.bounds.width, value.bounds.height);
  }

  // The top left of the polygons' bounds. The component draws its import
  // shifted back by it, so that the bounds start at its origin.
  Offset _topLeft = polygons.bounds.topLeft;

  // The game's GPU renderer, once the component is mounted in a game with
  // HasVectorRasterizer.
  VectorRasterizerBackend? _gpu;

  SharedScene? _shared;

  // The games in which a component warned that it ignores its paint layers,
  // and _noGame for components outside a game with HasVectorRasterizer.
  static final _warnedOfLayers = Expando<bool>('warned of layers');
  static final _noGame = Object();

  // The paint fields, glow and backend of its last import, or of its last
  // failed attempt to import. Null before it's first drawn.
  PaintFields? _fields;
  VectorRasterizerGlow? _glow;
  VectorRasterizerBackend? _backend;

  // Its game, if the game has HasVectorRasterizer, which frees the imports that
  // it retires.
  HasVectorRasterizer? _game;

  /// For tests: the import it draws, or null before it's drawn into a game's
  /// canvas, or while its paint can't be imported.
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
    // Not in release builds, whose users can't act on it.
    if (!kReleaseMode &&
        hasPaintLayers &&
        _warnedOfLayers[_game ?? _noGame] == null) {
      _warnedOfLayers[_game ?? _noGame] = true;
      debugPrint(
        'flame_vector_rasterizer: a RasterizerPolygonsComponent ignores its '
        "paint layers; draw the polygons' path with a RasterizerPathComponent "
        'instead',
      );
    }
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
    canvas
      ..save()
      ..translate(-_topLeft.dx, -_topLeft.dy)
      ..drawPath(polygons.path, paint)
      ..restore();
  }

  /// Returns the import to draw into [canvas], and imports the polygons again
  /// if the paint, [glow] or backend (see [backendFor]) changed.
  ///
  /// Returns null outside a game with [HasVectorRasterizer], or if it can't
  /// import its paint.
  VectorRasterizerScene? _currentScene(Canvas canvas) {
    final gpu = _gpu;
    if (gpu == null) {
      return null;
    }
    final backend = backendFor(gpu, canvas);
    final fields = _fields;
    if (fields == null ||
        !fields.matches(paint) ||
        glow != _glow ||
        backend != _backend) {
      // Set first, so that it doesn't retry a failed import every frame.
      _fields = PaintFields(paint, layerOnly: true);
      _glow = glow;
      _backend = backend;
      _release();
      final layer = layerOf(paint);
      if (VectorRasterizerScene.canDraw(layer)) {
        _shared = acquireScene(
          polygons,
          gpu,
          backend,
          maxSize,
          glow,
          [layer],
          () => VectorRasterizerScene.fromPolygons(
            [(polygons: polygons, paint: layer)],
            backend: backend,
            maxSize: maxSize,
            glow: glow,
            separate: separate,
          ),
          separate: separate,
        );
      }
    }
    return _shared?.scene;
  }

  /// Stops using its import, and frees it if no other component uses it:
  /// right away if [now], or else at the game's next update.
  void _release({bool now = false}) {
    final shared = _shared;
    if (shared == null) {
      return;
    }
    _shared = null;
    final scene = releaseScene(polygons, shared);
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
  /// uses it. A later draw imports the polygons again.
  ///
  /// `releaseRemoved`, `releaseScenes` and [onRemove] call it outside a
  /// frame.
  void _releaseAll() {
    _release(now: true);
    _fields = null;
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
