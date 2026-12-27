import 'dart:ui';

import 'package:flame/src/camera/viewport.dart';
import 'package:meta/meta.dart';
import 'package:vector_math/vector_math.dart';

/// [FixedAspectRatioViewport] is a rectangular viewport which auto-expands to
/// take as much space as possible within the canvas, while maintaining a fixed
/// aspect ratio.
///
/// This viewport will automatically adjust its size and position when the
/// game canvas changes in size. At the same time, manually changing the size
/// of this viewport is not supported.
class FixedAspectRatioViewport({
  /// The ratio of width to height of the viewport.
  required final double aspectRatio,
  super.children,
}) extends Viewport {
  this : assert(aspectRatio > 0);

  Rect _clipRect = Rect.zero;

  @override
  @mustCallSuper
  void onLoad() {
    final canvasSize = findGame()!.canvasSize;
    _handleResize(canvasSize);
  }

  @override
  void onGameResize(Vector2 size) {
    if (isLoaded) {
      super.onGameResize(size);
    }
    _handleResize(size);
  }

  void _handleResize(Vector2 canvasSize) {
    size = fitSize(canvasSize);
    var left = (canvasSize.x - size.x) / 2;
    var top = (canvasSize.y - size.y) / 2;
    final pixelRatio = snappingPixelRatio;
    if (pixelRatio != null) {
      // Centering can put the viewport half a physical pixel off the grid.
      left = (left * pixelRatio).roundToDouble() / pixelRatio;
      top = (top * pixelRatio).roundToDouble() / pixelRatio;
    }
    position.x = left + anchor.x * size.x;
    position.y = top + anchor.y * size.y;
    _clipRect = Rect.fromLTRB(0, 0, size.x, size.y);
  }

  /// Returns the size that the viewport should have within a canvas of the
  /// given [canvasSize].
  @protected
  Vector2 fitSize(Vector2 canvasSize) {
    final availableWidth = canvasSize.x;
    final availableHeight = canvasSize.y;
    return (availableHeight * aspectRatio > availableWidth)
        ? Vector2(availableWidth, availableWidth / aspectRatio)
        : Vector2(availableHeight * aspectRatio, availableHeight);
  }

  @override
  void clip(Canvas canvas) => canvas.clipRect(_clipRect, doAntiAlias: false);

  @override
  bool containsLocalPoint(Vector2 point) {
    final x = point.x;
    final y = point.y;
    return x >= 0 && y >= 0 && x <= size.x && y <= size.y;
  }

  @override
  void onViewportResize() {
    final desiredWidth = size.y * aspectRatio;
    if (desiredWidth > size.x) {
      size.y = size.x / aspectRatio;
    } else {
      size.x = desiredWidth;
    }

    final x = size.x / 2;
    final y = size.y / 2;
    _clipRect = Rect.fromLTRB(-x, -y, x, y);
  }
}
