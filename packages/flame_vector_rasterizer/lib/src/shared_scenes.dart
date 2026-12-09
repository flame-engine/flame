import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:vector_rasterizer/vector_rasterizer.dart';

// Lets the package's components share imports: the VectorRasterizerScenes made
// from a path or polygons, kept per path or polygons object. The package
// doesn't export these.

/// For each component that has imports, the function that releases them all.
final _releases = Expando<void Function()>('scene releases');

/// Registers [release] as the function that [releaseScenes] calls to release
/// all of [component]'s imports.
void onReleaseScenes(Component component, void Function() release) =>
    _releases[component] = release;

/// Releases the imports of all the components in [game]'s tree when the game
/// is removed, and those of the components removed from it since its last
/// [releaseRemoved].
///
/// Flame doesn't remove a game's components when it removes the game, so the
/// components can't release their imports themselves.
void releaseScenes(Component game) {
  for (final component in game.descendants()) {
    _releases[component]?.call();
  }
  final removed = _removed[game];
  if (removed == null) {
    return;
  }
  for (final component in removed) {
    _releases[component]?.call();
  }
  removed.clear();
}

/// The components removed from each game with HasVectorRasterizer that still
/// hold their imports, until the game's [releaseRemoved].
final _removed = Expando<Set<Component>>('removed components');

/// Releases [component]'s imports at [game]'s next [releaseRemoved], as
/// [component] is removed from [game], unless it's mounted in [game] again by
/// then.
///
/// So a component moved to another parent in the same game, which Flame
/// removes and adds again, keeps its imports rather than importing again.
void releaseLater(Component game, Component component) =>
    (_removed[game] ??= {}).add(component);

/// Releases the imports of the components removed from [game] since the last
/// call that weren't mounted in [game] again.
///
/// A game with HasVectorRasterizer calls it at the end of its update, once
/// Flame has removed and added components.
void releaseRemoved(Component game) {
  final removed = _removed[game];
  if (removed == null || removed.isEmpty) {
    return;
  }
  for (final component in removed) {
    // A component moved to another game, which releases only the imports of
    // its own tree, releases them here.
    if (!component.isMounted || !identical(component.findGame(), game)) {
      _releases[component]?.call();
    }
  }
  removed.clear();
}

/// The imports that no component of a game uses any more, until the game's
/// [freeRetired].
final _retired = Expando<List<VectorRasterizerScene>>('retired scenes');

/// Frees [scene] at [game]'s next [freeRetired], after the frames that drew it
/// have rendered.
void retireScene(Component game, VectorRasterizerScene scene) =>
    (_retired[game] ??= []).add(scene);

/// For tests: how many imports [game] retired that aren't freed yet.
@visibleForTesting
int debugRetiredCount(Component game) => _retired[game]?.length ?? 0;

/// Frees the imports retired in [game].
///
/// A game with HasVectorRasterizer calls it in its update, outside any frame,
/// and when it's removed.
void freeRetired(Component game) {
  final scenes = _retired[game];
  if (scenes == null) {
    return;
  }
  for (final scene in scenes) {
    scene.dispose();
  }
  scenes.clear();
}

/// The imports of each path or polygons, shared by the components made with
/// it.
final _scenes = Expando<List<SharedScene>>('shared scenes');

/// Returns the backend to import for a game's [gpu] renderer, to draw into
/// [canvas].
///
/// It's the backend of [canvas]'s frame if [canvas] is a
/// [VectorRasterizerCanvas]. Otherwise, as before the renderer is ready, it's
/// the backend that the renderer is expected to have: the canvas renderer's
/// when the GPU renderer isn't supported or [VectorRasterizer.forceCanvas] is
/// set. A frame's backend can differ from the expected one, such as after a GPU
/// renderer timed out while compiling its shaders.
VectorRasterizerBackend backendFor(
  VectorRasterizerBackend gpu,
  Canvas canvas,
) => canvas is VectorRasterizerCanvas
    ? canvas.backend
    : VectorRasterizer.of(gpu).backend;

/// Returns an import of [source], a path or polygons, for [gpu], [backend],
/// [maxSize], [glow], [separate] and [paints].
///
/// It returns a matching import that another component made, if there is
/// one. Otherwise it calls [import] to make a new one for [backend].
SharedScene acquireScene(
  Object source,
  VectorRasterizerBackend gpu,
  VectorRasterizerBackend backend,
  double maxSize,
  VectorRasterizerGlow? glow,
  List<Paint> paints,
  VectorRasterizerScene Function() import, {
  bool separate = false,
}) {
  final scenes = _scenes[source] ??= [];
  for (final shared in scenes) {
    if (shared.matches(
      gpu,
      maxSize,
      backend,
      glow,
      paints,
      separate: separate,
    )) {
      shared.users++;
      return shared;
    }
  }
  final shared = SharedScene(
    gpu,
    maxSize,
    glow,
    [for (final p in paints) PaintFields(p)],
    import(),
    separate: separate,
  );
  scenes.add(shared);
  return shared;
}

/// Stops a component from using [shared], an import of [source].
///
/// Returns the import's scene if no other component uses it, so that the
/// caller can free it.
VectorRasterizerScene? releaseScene(Object source, SharedScene shared) {
  if (--shared.users > 0) {
    return null;
  }
  _scenes[source]!.remove(shared);
  return shared.scene;
}

/// An import of a path or polygons, which [users] components draw.
///
/// Components share it only if they draw it with the same renderer, maximum
/// size, glow, [separate] setting and paints.
class SharedScene(
  /// The game's GPU renderer that the import is for.
  final VectorRasterizerBackend gpu,

  /// The maximum size that the import is for.
  final double maxSize,

  /// The glow of the import.
  final VectorRasterizerGlow? glow,

  /// The fields of the paints of the import.
  final List<PaintFields> fields,

  /// The import.
  final VectorRasterizerScene scene, {

  /// Whether the import fills each polygon on its own.
  required final bool separate,
}) {
  /// Creates a shared import of [scene], drawn by one component.
  this;

  /// How many components draw it.
  int users = 1;

  /// Returns whether this is the import for [gpu], [maxSize], [glow],
  /// [separate] and [paints].
  ///
  /// [backend] is the backend to import for (see [backendFor]). An import
  /// made for another backend, such as one made before the GPU renderer fell
  /// back to the canvas renderer, doesn't match.
  bool matches(
    VectorRasterizerBackend gpu,
    double maxSize,
    VectorRasterizerBackend backend,
    VectorRasterizerGlow? glow,
    List<Paint> paints, {
    required bool separate,
  }) {
    if (gpu != this.gpu ||
        maxSize != this.maxSize ||
        backend != scene.backend ||
        glow != this.glow ||
        separate != this.separate ||
        paints.length != fields.length) {
      return false;
    }
    for (var i = 0; i < paints.length; i++) {
      if (!fields[i].matches(paints[i])) {
        return false;
      }
    }
    return true;
  }
}

/// A copy of the paint fields that a component imported its path or
/// polygons with.
///
/// It also copies the fields that decide whether the component can import
/// them at all ([VectorRasterizerScene.canDraw]).
///
/// With [layerOnly], [matches] compares only the fields that a component
/// without paint layers draws its layer with, and ignores the color's alpha.
class PaintFields(
  Paint paint, {

  /// Whether [matches] compares only the fields that a layer draws with.
  final bool layerOnly = false,
}) {
  /// Creates a copy of [paint]'s fields.
  this;

  final Color _color = paint.color;
  final PaintingStyle _style = paint.style;
  final double _strokeWidth = paint.strokeWidth;
  final StrokeCap _strokeCap = paint.strokeCap;
  final StrokeJoin _strokeJoin = paint.strokeJoin;

  // In Flutter 3.47, the getter doesn't return the real limit, which
  // vector_rasterizer corrects when it imports the path. Comparing two getter
  // values still detects a change.
  final double _strokeMiterLimit = paint.strokeMiterLimit;
  final BlendMode _blendMode = paint.blendMode;
  final bool _isAntiAlias = paint.isAntiAlias;
  final bool _invertColors = paint.invertColors;
  final Shader? _shader = paint.shader;
  final ColorFilter? _colorFilter = paint.colorFilter;
  final MaskFilter? _maskFilter = paint.maskFilter;
  final ImageFilter? _imageFilter = paint.imageFilter;

  /// Returns whether [paint]'s fields match these.
  bool matches(Paint paint) {
    final color = paint.color;
    if (!(layerOnly
            ? color.r == _color.r &&
                  color.g == _color.g &&
                  color.b == _color.b &&
                  color.colorSpace == _color.colorSpace
            : color == _color) ||
        paint.style != _style ||
        paint.strokeWidth != _strokeWidth ||
        paint.strokeCap != _strokeCap ||
        paint.strokeJoin != _strokeJoin ||
        paint.strokeMiterLimit != _strokeMiterLimit ||
        paint.isAntiAlias != _isAntiAlias ||
        paint.shader != _shader) {
      return false;
    }
    return layerOnly ||
        paint.blendMode == _blendMode &&
            paint.invertColors == _invertColors &&
            paint.colorFilter == _colorFilter &&
            paint.maskFilter == _maskFilter &&
            paint.imageFilter == _imageFilter;
  }
}

/// Returns the paint that a component without paint layers draws its layer
/// with.
///
/// It's a copy of [paint] with an opaque color, and without the fields that
/// the component applies to the layer afterwards: the blend mode, the color,
/// image and mask filters, and color inversion.
Paint layerOf(Paint paint) => Paint.from(paint)
  ..color = paint.color.withValues(alpha: 1)
  ..blendMode = BlendMode.srcOver
  ..colorFilter = null
  ..imageFilter = null
  ..maskFilter = null
  ..invertColors = false;
