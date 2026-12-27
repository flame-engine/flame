import 'package:flame_devtools/material.dart';
import 'package:flame_devtools/widgets/live_text_form_field.dart';

/// A text field for a color as `#AARRGGBB`, with a swatch that shows the color.
///
/// It goes back to [value] when the edit is done, so that has to be read again
/// before [onChanged] completes.
class const ColorFormField({
  required final String value,
  required final Future<void> Function(String) onChanged,
  super.key,
}) extends StatelessWidget {
  static final _code = RegExp(r'^#([0-9a-fA-F]{8})$');

  /// Returns the color for a [code] like `#AARRGGBB`, or null if it isn't one.
  static Color? parse(String code) {
    final argb = _code.firstMatch(code)?[1];
    return argb == null ? null : Color(int.parse(argb, radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    final color = parse(value);
    return Row(
      spacing: 8,
      children: [
        if (color != null) ColorSwatchBox(color: color),
        Expanded(
          child: LiveTextFormField(
            value: value,
            showsValueAfterSending: true,
            validator: (text) =>
                parse(text) == null ? 'Must be like #AARRGGBB' : null,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

/// A small box that is filled with [color], on top of a checkerboard so that
/// its transparency is visible.
class const ColorSwatchBox({
  required final Color color,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outline),
      ),
      child: CustomPaint(painter: _SwatchPainter(color)),
    );
  }
}

class const _SwatchPainter(final Color color) extends CustomPainter {
  static const _squaresPerSide = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = Colors.white);
    final squareSize = size / _squaresPerSide.toDouble();
    final squarePaint = Paint()..color = Colors.grey;
    for (var x = 0; x < _squaresPerSide; x++) {
      for (var y = x % 2; y < _squaresPerSide; y += 2) {
        final offset = Offset(x * squareSize.width, y * squareSize.height);
        canvas.drawRect(offset & squareSize, squarePaint);
      }
    }
    canvas.drawRect(rect, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SwatchPainter oldDelegate) => oldDelegate.color != color;
}
