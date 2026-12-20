import 'dart:math' as math;

import 'package:flame_studio/repositories/repositories.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yaru/yaru.dart';

/// {@template component_type_icon}
/// The icon of the components of [type]: the outline of their shape,
/// dashed for hitboxes, in the color and size of the surrounding
/// [IconTheme].
///
/// Yaru has no shape icons, so they are drawn in its outlined style.
/// {@endtemplate}
class const ComponentTypeIcon(
  /// The type whose icon is shown.
  final ComponentType type, {

  /// The size of the icon. Defaults to the [IconTheme] size.
  final double? size,
  super.key,
}) extends StatelessWidget {
  /// {@macro component_type_icon}
  this;

  @override
  Widget build(BuildContext context) {
    if (type == ComponentType.sprite) {
      return Icon(YaruIcons.image, size: size);
    }
    final iconTheme = IconTheme.of(context);
    final extent = size ?? iconTheme.size ?? kYaruIconSize;
    return SizedBox.square(
      dimension: extent,
      child: CustomPaint(
        painter: _ShapePainter(
          type: type,
          color: iconTheme.color ?? Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
  }
}

class _ShapePainter({
  required final ComponentType type,
  required final Color color,
}) extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.shortestSide / 12;
    final bounds = (Offset.zero & size).deflate(size.shortestSide / 6);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final path = switch (type) {
      ComponentType.rectangle || ComponentType.rectangleHitbox =>
        Path()
          ..addRRect(RRect.fromRectAndRadius(bounds, Radius.circular(stroke))),
      ComponentType.circle ||
      ComponentType.circleHitbox => Path()..addOval(bounds),
      ComponentType.polygon || ComponentType.polygonHitbox => _pentagon(bounds),
      ComponentType.position => _corners(bounds),
      ComponentType.sprite => Path(),
    };
    canvas.drawPath(type.isHitbox ? _dashed(path, stroke * 2) : path, paint);
  }

  /// A regular pentagon, pointing up, inside [bounds].
  static Path _pentagon(Rect bounds) {
    final radius = bounds.shortestSide / 2;
    final points = [
      for (var i = 0; i < 5; i++)
        bounds.center +
            Offset.fromDirection(-math.pi / 2 + i * 2 * math.pi / 5, radius),
    ];
    return Path()..addPolygon(points, true);
  }

  /// The four corners of [bounds]: a component that draws nothing, only
  /// takes up space.
  static Path _corners(Rect bounds) {
    final arm = bounds.shortestSide / 3;
    final path = Path();
    for (final (corner, dx, dy) in [
      (bounds.topLeft, 1.0, 1.0),
      (bounds.topRight, -1.0, 1.0),
      (bounds.bottomRight, -1.0, -1.0),
      (bounds.bottomLeft, 1.0, -1.0),
    ]) {
      path
        ..moveTo(corner.dx + dx * arm, corner.dy)
        ..lineTo(corner.dx, corner.dy)
        ..lineTo(corner.dx, corner.dy + dy * arm);
    }
    return path;
  }

  /// [path] drawn as dashes of length [dash], with gaps as long.
  static Path _dashed(Path path, double dash) {
    final dashed = Path();
    for (final metric in path.computeMetrics()) {
      for (var start = 0.0; start < metric.length; start += dash * 2) {
        dashed.addPath(
          metric.extractPath(start, math.min(start + dash, metric.length)),
          Offset.zero,
        );
      }
    }
    return dashed;
  }

  @override
  bool shouldRepaint(_ShapePainter oldDelegate) =>
      oldDelegate.type != type || oldDelegate.color != color;
}
