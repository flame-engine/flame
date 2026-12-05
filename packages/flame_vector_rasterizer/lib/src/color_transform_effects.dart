import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/rendering.dart' show hueRotationMatrix;
import 'package:vector_rasterizer/vector_rasterizer.dart';

/// Makes Flame's `tint` and `hue` set color filters that apply to each path
/// of a component's vector content.
///
/// It's for components that draw their content with their [paint], as
/// [VectorRasterizerCanvas.drawScene] does. [VectorRasterizerColorTransform]
/// makes the filters and can read them back, so tinted components can still
/// share a run of [VectorRasterizerCanvas]. [VectorRasterizerCanvas] can't read
/// any other filter on [paint], so such a filter starts a new run.
mixin ColorTransformEffects on HasPaint {
  /// Tints [paint] as Flame does, with a filter from
  /// [VectorRasterizerColorTransform] when it can make one.
  @override
  void tint(Color color, {Object? paintId}) {
    final transform = VectorRasterizerColorTransform.mode(
      color,
      BlendMode.srcATop,
    );
    if (transform == null) {
      return super.tint(color, paintId: paintId);
    }
    _setFilter(getPaint(paintId), transform.filter);
    onChanged();
  }

  /// Rotates the hue of [paint] as Flame does, with a filter from
  /// [VectorRasterizerColorTransform].
  ///
  /// Flame also sets the filter on each paint layer. This mixin leaves the
  /// layers' own filters unchanged, because the filter of [paint] already
  /// applies over them.
  ///
  /// It runs Flame's setter, then sets the filters again, so it costs about
  /// 2-4 times as much, more with more layers. That matters only for many
  /// components whose hue changes each frame, as with a `HueEffect`.
  @override
  set hue(double value) {
    if (value == hue) {
      return;
    }
    final layers = hasPaintLayers ? paintLayers : const <Paint>[];
    final filters = [for (final layer in layers) layer.colorFilter];
    super.hue = value;
    for (final (i, layer) in layers.indexed) {
      _setFilter(layer, filters[i]);
    }
    if (value != 0) {
      final transform = VectorRasterizerColorTransform.matrix(
        hueRotationMatrix(value),
      );
      if (transform != null) {
        _setFilter(paint, transform.filter);
      }
    }
    // Flame's setter calls onChanged before the filters above are set.
    onChanged();
  }

  /// Sets [filter] on [paint], even if the paint already has an equal one.
  ///
  /// On the web, CanvasKit's paint keeps its current filter when the new one is
  /// equal, but [VectorRasterizerColorTransform.of] only reads back the filter
  /// object it made.
  static void _setFilter(Paint paint, ColorFilter? filter) => paint
    ..colorFilter = null
    ..colorFilter = filter;
}
