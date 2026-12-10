import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/rendering.dart' show hueRotationMatrix;
import 'package:vector_rasterizer/vector_rasterizer.dart';

/// Makes Flame's `tint` and `hue` set [VectorRasterizerColorTransform]
/// filters, which filter each path of a component's vector content.
///
/// Use it on components that draw with their [paint], as
/// [VectorRasterizerCanvas.drawScene] does. The canvas can read these
/// filters back, so tinted components still share a run. Any other color
/// filter on [paint] starts a new run.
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
  /// Unlike Flame, it leaves the paint layers' own filters unchanged, because
  /// the filter of [paint] already applies over them.
  ///
  /// It costs about 2-4 times as much as Flame's setter, which matters only
  /// for many components whose hue changes each frame.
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
  /// CanvasKit keeps a paint's filter when the new one is equal, but
  /// [VectorRasterizerColorTransform.of] reads back only the object it made.
  static void _setFilter(Paint paint, ColorFilter? filter) => paint
    ..colorFilter = null
    ..colorFilter = filter;
}
