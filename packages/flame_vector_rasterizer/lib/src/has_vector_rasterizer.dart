import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart' show WidgetComponent, World;
import 'package:flame/game.dart';
import 'package:flame_vector_rasterizer/src/internal.dart';
import 'package:flame_vector_rasterizer/src/rasterizer_path_component.dart';
import 'package:flame_vector_rasterizer/src/rasterizer_polygons_component.dart';
import 'package:flame_vector_rasterizer/src/rasterizer_svg.dart'
    show RasterizerSvg;
import 'package:flame_vector_rasterizer/src/rasterizer_widget_component.dart';
import 'package:flame_vector_rasterizer/src/shared_scenes.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show MediaQuery;
import 'package:vector_rasterizer/vector_rasterizer.dart';

/// Draws a game's [RasterizerSvg]s, [RasterizerPathComponent]s and
/// [RasterizerPolygonsComponent]s with vector_rasterizer.
///
/// While the game draws its component tree, the mixin wraps the game's canvas
/// in a [VectorRasterizerCanvas]. That canvas adds the vector content to the
/// renderer's frame in runs: consecutive draws that the renderer batches
/// together. After the tree is drawn, and before Flutter rasterizes the
/// painting, the mixin renders the frame once. The mesh renderer renders each
/// run into an image of its own, and the atlas renderer renders all runs into
/// an atlas. The canvas renderer has nothing left to render, because it draws
/// each run's paths straight into the game's canvas.
///
/// The game creates its renderer when it's first drawn, or when
/// [rasterizerReady] is first read, such as in `onLoad`. It creates the
/// [rasterizerGpu] renderer when that's supported, or else the canvas
/// renderer, the same choice that [RasterizerSvg] makes for its imports.
/// Until the renderer is ready, vector content drawn into the game's canvas
/// draws nothing. Once it's ready, the game paints again, even if paused.
///
/// On OpenGL ES, creating a GPU renderer compiles its shaders, which takes up
/// to a second ([VectorRasterizer.allowOpenGles]). [rasterizerReady] completes
/// after that, so a game that awaits it in `onLoad` shows `GameWidget`'s
/// `loadingBuilder` in the meantime.
///
/// When the game is larger than the renderer's largest viewport
/// ([VectorRasterizerRenderer.maxViewportSize] per side), such as a window over
/// 4096 device pixels wide on OpenGL ES, the renderer draws the vectors at a
/// lower resolution that fits. Their images then scale up and look a little
/// softer.
///
/// It works on a [FlameGame] with any world [W], such as a `Forge2DGame`.
/// Dart infers [W] from the game's class, so `with HasVectorRasterizer` is
/// enough.
mixin HasVectorRasterizer<W extends World> on FlameGame<W> {
  VectorRasterizerRenderer? _renderer;
  final VectorRasterizerCanvas _canvas = VectorRasterizerCanvas();

  /// How many frames the renderer keeps in flight, at least 2.
  ///
  /// It's passed to [VectorRasterizerRenderer.create] as `slots`. Each frame in
  /// flight has its own atlas pages or run targets, and costs their memory.
  /// A frame's images stay valid until that many frames later. 2 are enough,
  /// unless the app captures the game's frames after they're drawn, such as
  /// with `RepaintBoundary.toImage`: then it needs 3. The game reads this
  /// once, when it creates the renderer.
  int get rasterizerSlots => 2;

  /// The GPU renderer to draw with when it's supported; otherwise the canvas
  /// renderer draws.
  ///
  /// By default it's [VectorRasterizerBackend.mesh], the mesh renderer, which
  /// imports each SVG once into triangles. [VectorRasterizerBackend.gpu] picks
  /// the atlas renderer, which rasterizes the SVGs each frame. For the canvas
  /// renderer, set [VectorRasterizer.forceCanvas] instead. The game's
  /// [RasterizerSvg]s should be loaded for the same renderer
  /// ([RasterizerSvg.load]'s `gpu`): one loaded for another renderer draws its
  /// paths with dart:ui instead, which ends the run. The game reads this once,
  /// when it creates the renderer.
  VectorRasterizerBackend get rasterizerGpu => VectorRasterizerBackend.mesh;

  /// The mesh renderer's samples per pixel, 4 or 1.
  ///
  /// It's passed to [VectorRasterizerRenderer.create] as `meshSamples`. With 4,
  /// the renderer antialiases edges where offscreen MSAA is supported. With 1,
  /// edges are aliased, which costs the GPU less. The game reads this once,
  /// when it creates the renderer.
  int get rasterizerMeshSamples => 4;

  /// Whether the atlas renderer draws curves as quadratics rather than as
  /// line segments.
  ///
  /// The mesh renderer ignores it, as it flattens curves once, when the SVGs
  /// are loaded.
  bool rasterizeCurves = true;

  /// The renderer, or null until it's ready.
  VectorRasterizerRenderer? get rasterizer => _renderer;

  /// The last frame drawn, with its runs, entries, timings and atlas pages,
  /// or null until the renderer has drawn one.
  ///
  /// The renderer reuses one frame object, so while the game draws its tree
  /// this is the frame in progress, except while it draws its first frame,
  /// when it's still null. It stays valid until the next frame begins, and is
  /// null after the game is removed.
  VectorRasterizerFrame? get rasterizerFrame => _lastFrame;
  VectorRasterizerFrame? _lastFrame;

  /// Completes with the renderer when it can draw, which on OpenGL ES is
  /// after its shaders have compiled.
  ///
  /// If creating the [rasterizerGpu] renderer fails, it completes with the
  /// canvas renderer instead. If the game is removed in the meantime, or was
  /// removed and isn't mounted again, it completes with a renderer that's
  /// already disposed of. If [rasterizerGpu] is the canvas renderer, or
  /// [rasterizerSlots] or [rasterizerMeshSamples] has a value that
  /// [VectorRasterizerRenderer.create] rejects, reading this throws an
  /// [ArgumentError] right away, and so does every frame the game draws.
  Future<VectorRasterizerRenderer> get rasterizerReady {
    if (_creating == null) {
      _checkSettings();
    }
    return _creating ??= _create();
  }

  Future<VectorRasterizerRenderer>? _creating;

  // Checks the settings as VectorRasterizerRenderer.create does, but
  // synchronously. Otherwise create's future would fail, and nothing awaits it
  // while the game draws.
  void _checkSettings() {
    final gpu = rasterizerGpu;
    if (gpu == VectorRasterizerBackend.canvas) {
      throw ArgumentError.value(
        gpu,
        'rasterizerGpu',
        'Not a GPU renderer; set VectorRasterizer.forceCanvas for the canvas '
            'renderer',
      );
    }
    final slots = rasterizerSlots;
    if (slots < 2) {
      throw ArgumentError.value(slots, 'rasterizerSlots', 'At least 2');
    }
    final samples = rasterizerMeshSamples;
    if (samples != 1 && samples != 4) {
      throw ArgumentError.value(
        samples,
        'rasterizerMeshSamples',
        'Either 1 or 4',
      );
    }
  }

  // How many times the game was removed, and whether it was removed and isn't
  // mounted again. _create disposes of a renderer whose creation finishes
  // after a removal, or while the game is removed, so that a game that isn't
  // drawn doesn't keep it.
  int _removals = 0;
  bool _removed = false;

  /// For tests: creates the renderer as the game does, before any fallback
  /// to the canvas renderer.
  @protected
  @visibleForTesting
  Future<VectorRasterizerRenderer> debugCreateRenderer() =>
      VectorRasterizerRenderer.create(
        slots: rasterizerSlots,
        gpu: rasterizerGpu,
        meshSamples: rasterizerMeshSamples,
      );

  Future<VectorRasterizerRenderer> _create() async {
    final removals = _removals;
    final gpu = rasterizerGpu;
    final state = VectorRasterizer.of(gpu);
    final support = state.support;
    // Not in release builds, whose users can't act on it.
    if (support != VectorRasterizerSupport.supported && !kReleaseMode) {
      final detail = state.supportDetail;
      debugPrint(
        "flame_vector_rasterizer: vector_rasterizer's "
        '${gpu == VectorRasterizerBackend.mesh ? 'mesh' : 'atlas'} renderer is '
        'unsupported here (${support.name}${detail == null ? '' : ': $detail'}'
        '), so its canvas renderer draws',
      );
    }
    VectorRasterizerRenderer renderer;
    try {
      renderer = await debugCreateRenderer();
    } on Object catch (error, stack) {
      // Falls back rather than throwing again, or the game would never draw
      // its vector content. Silent: not printed in release builds.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'flame_vector_rasterizer',
          context: ErrorDescription(
            "while creating vector_rasterizer's "
            '${gpu == VectorRasterizerBackend.mesh ? 'mesh' : 'atlas'} '
            'renderer; its canvas renderer draws instead',
          ),
          silent: true,
        ),
      );
      renderer = await VectorRasterizerRenderer.create(
        slots: rasterizerSlots,
        backend: VectorRasterizerBackend.canvas,
      );
    }
    if (support == VectorRasterizerSupport.supported &&
        state.support == VectorRasterizerSupport.warmUpTimeout &&
        !kReleaseMode) {
      debugPrint(
        "flame_vector_rasterizer: vector_rasterizer's "
        '${gpu == VectorRasterizerBackend.mesh ? 'mesh' : 'atlas'} '
        'renderer timed out (${state.supportDetail}), so its canvas '
        'renderer draws',
      );
    }
    if (removals != _removals) {
      renderer.dispose();
      return renderer;
    }
    if (_removed) {
      renderer.dispose();
      // So that the game creates a renderer again if it's mounted again.
      _creating = null;
      return renderer;
    }
    _renderer = renderer;
    // A paused game doesn't paint again by itself, and its last paint drew no
    // vector content.
    final root = findRootGame();
    if (root != null && root.isAttached) {
      root.renderBox.markNeedsPaint();
    }
    return renderer;
  }

  @override
  @mustCallSuper
  void onMount() {
    _removed = false;
    super.onMount();
  }

  @override
  @mustCallSuper
  void update(double dt) {
    super.update(dt);
    // The components removed in this update and not added again, such as to
    // another parent, release their imports.
    releaseRemoved(this);
    // After the frames that drew them have rendered, even if the components
    // that retired them don't update, as in a paused world.
    freeRetired(this);
  }

  // Whether it warned that a WidgetComponent paints nothing once the renderer
  // is ready.
  bool _warnedOfWidgets = false;

  // Flame calls it when a WidgetComponent is mounted.
  @override
  void registerWidgetComponent(WidgetComponent component) {
    // Not in release builds, whose users can't act on it.
    if (component is! RasterizerWidgetComponent &&
        !_warnedOfWidgets &&
        !kReleaseMode) {
      _warnedOfWidgets = true;
      debugPrint(
        'flame_vector_rasterizer: a WidgetComponent paints nothing in a game '
        'with HasVectorRasterizer once its renderer is ready; use a '
        'RasterizerWidgetComponent instead',
      );
    }
    // Flame marks it internal, but it's the only call where the game sees each
    // WidgetComponent as it's mounted.
    // ignore: invalid_use_of_internal_member
    super.registerWidgetComponent(component);
  }

  // The tree's traversal, rather than render: FlameGame.render traverses the
  // tree only when it has no parent, while a game nested in another one draws
  // its children from renderTree, after its render.
  @override
  @mustCallSuper
  void renderTree(Canvas canvas) {
    final renderer = _renderer;
    var pixelRatio = _pixelRatio();
    var w = (canvasSize.x * pixelRatio).ceil();
    var h = (canvasSize.y * pixelRatio).ceil();
    if (renderer == null || w <= 0 || h <= 0) {
      rasterizerReady;
      final outer = unreadyCanvas;
      unreadyCanvas = canvas;
      try {
        super.renderTree(canvas);
      } finally {
        unreadyCanvas = outer;
      }
      return;
    }
    // When the canvas is larger than the renderer's largest viewport, such as
    // a window over 4096 pixels wide on OpenGL ES, the vectors render at a
    // lower pixel ratio that fits. Their images are then scaled up and
    // smoothed.
    final maxSize = renderer.maxViewportSize;
    var filterQuality = FilterQuality.none;
    if (maxSize != null && (w > maxSize || h > maxSize)) {
      pixelRatio *= maxSize / math.max(w, h);
      w = math.min(maxSize, (canvasSize.x * pixelRatio).ceil());
      h = math.min(maxSize, (canvasSize.y * pixelRatio).ceil());
      filterQuality = FilterQuality.low;
    }
    final frame = renderer.beginFrame(w, h, curves: rasterizeCurves);
    _canvas.begin(canvas, frame, pixelRatio, filterQuality: filterQuality);
    try {
      super.renderTree(_canvas);
    } finally {
      // Render the frame even if a component threw, because the canvas
      // already holds the images of the runs that ended before the error.
      _canvas.end();
      frame.render();
      _lastFrame = frame;
    }
  }

  // The device pixel ratio of the game's view, read each frame. It reads
  // MediaQuery without depending on it, because a dependency taken during
  // paint would make the game widget rebuild.
  double _pixelRatio() =>
      buildContext
          ?.getInheritedWidgetOfExactType<MediaQuery>()
          ?.data
          .devicePixelRatio ??
      PlatformDispatcher.instance.implicitView?.devicePixelRatio ??
      1;

  /// Disposes of the renderer and releases the imports of the game's
  /// [RasterizerPathComponent]s and [RasterizerPolygonsComponent]s, and
  /// does the same for the games with [HasVectorRasterizer] nested in it.
  ///
  /// If the game is drawn again, the components import their paths and
  /// polygons again.
  ///
  /// Flame doesn't tell a nested game when the game above it is removed. So
  /// a game with [HasVectorRasterizer] nested in a plain [FlameGame] keeps its
  /// renderer until it's removed itself: give the outer game
  /// [HasVectorRasterizer] too, or call the nested game's [onRemove] from the
  /// outer game's.
  @override
  @mustCallSuper
  void onRemove() {
    releaseScenes(this);
    _disposeRenderer();
    for (final nested in descendants().whereType<HasVectorRasterizer>()) {
      // Also for the components just removed from it.
      releaseScenes(nested);
      nested._disposeRenderer();
    }
    _removed = true;
    super.onRemove();
  }

  // Disposes of the renderer, frees the retired imports, and makes a renderer
  // whose creation is pending dispose of itself.
  void _disposeRenderer() {
    freeRetired(this);
    _renderer?.dispose();
    _renderer = null;
    _lastFrame = null;
    _creating = null;
    _removals++;
  }
}
