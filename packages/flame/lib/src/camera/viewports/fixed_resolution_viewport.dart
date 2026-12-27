import 'dart:math';

import 'package:flame/camera.dart';
import 'package:flame/extensions.dart';
import 'package:flame/src/effects/provider_interfaces.dart';

/// The [FixedResolutionViewport] is a rectangular viewport which auto-expands
/// to take as much space as possible within the canvas, while maintaining a
/// fixed resolution and aspect ratio. I.e. the viewport will always show the
/// same dimensions ([resolution]) of the game world, regardless of the size of
/// the canvas.
///
/// This viewport will automatically adjust its size and position when the
/// game canvas changes in size. At the same time, manually changing the size
/// of this viewport is not supported.
///
/// When the camera has [CameraComponent.pixelSnapping] enabled, the viewport
/// only scales the [resolution] up by whole numbers of physical pixels. It
/// then doesn't always reach the edges of the canvas, but each unit of the
/// [resolution] covers exactly the same number of pixels on the screen.
class FixedResolutionViewport({
  /// The resolution that the viewport should adhere to.
  required final Vector2 resolution,
  super.children,
}) extends FixedAspectRatioViewport implements ReadOnlyScaleProvider {
  this : super(aspectRatio: resolution.x / resolution.y);

  @override
  Vector2 get virtualSize => resolution;

  @override
  Vector2 get scale => transform.scale;

  final Vector2 _scaleVector = Vector2.zero();

  @override
  bool containsLocalPoint(Vector2 point) {
    final x = point.x;
    final y = point.y;
    return x >= 0 && y >= 0 && x <= virtualSize.x && y <= virtualSize.y;
  }

  @override
  void onViewportResize() {
    super.onViewportResize();
    final scaleX = size.x / resolution.x;
    final scaleY = size.y / resolution.y;
    _scaleVector.setAll(_snapScale(min(scaleX, scaleY)));
    transform.scale = _scaleVector;
    // The viewfinder was laid out before the scale changed, and it snaps its
    // zoom to the pixels of the scaled viewport.
    camera.viewfinder
      ..visibleRect = null
      ..onViewportResize();
  }

  @override
  Vector2 fitSize(Vector2 canvasSize) {
    final fitted = super.fitSize(canvasSize);
    if (snappingPixelRatio == null) {
      return fitted;
    }
    final scale = _snapScale(
      min(fitted.x / resolution.x, fitted.y / resolution.y),
    );
    return fitted..setValues(resolution.x * scale, resolution.y * scale);
  }

  /// Rounds the [scale] down so that each unit of the [resolution] covers a
  /// whole number of physical pixels, if the camera snaps to pixels.
  ///
  /// The [scale] is left as it is when the canvas is too small to give each
  /// unit of the [resolution] a physical pixel of its own.
  double _snapScale(double scale) {
    final pixelRatio = snappingPixelRatio;
    if (pixelRatio == null) {
      return scale;
    }
    // The tolerance keeps a scale that is already snapped from being rounded
    // down a whole pixel because of a floating point error.
    final physicalScale = (scale * pixelRatio + 1e-4).floorToDouble();
    return physicalScale >= 1 ? physicalScale / pixelRatio : scale;
  }

  @override
  Vector2 globalToLocal(Vector2 point, {Vector2? output}) {
    final viewportPoint = super.globalToLocal(point, output: output);
    return transform.globalToLocal(viewportPoint, output: output);
  }

  @override
  Vector2 localToGlobal(Vector2 point, {Vector2? output}) {
    final viewportPoint = transform.localToGlobal(point, output: output);
    return super.localToGlobal(viewportPoint, output: output);
  }

  @override
  void transformCanvas(Canvas canvas) {
    canvas.translate(size.x / 2, size.y / 2);
    super.transformCanvas(canvas);
    canvas.translate(-(size.x / 2) / scale.x, -(size.y / 2) / scale.y);
  }
}
