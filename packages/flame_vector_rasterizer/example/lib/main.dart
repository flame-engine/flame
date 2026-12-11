import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame_vector_rasterizer/flame_vector_rasterizer.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  runApp(GameWidget(game: MyGame()));
}

class MyGame() extends FlameGame with HasVectorRasterizer {
  @override
  Future<void> onLoad() async {
    await super.onLoad();
    final flame = await RasterizerSvg.load('assets/flame.svg');
    addAll([
      RasterizerSvgComponent(
        svg: flame,
        position: Vector2.all(100),
        size: Vector2.all(100),
      ),
      FlameComponent(flame, position: Vector2(100, 200)),
    ]);
  }
}

/// Draws its SVG from its own [render], as any component can.
class FlameComponent(this.svg, {super.position}) extends PositionComponent {
  this : super(size: Vector2.all(300));

  final RasterizerSvg svg;

  @override
  void render(Canvas canvas) {
    svg.render(canvas, size);
  }
}
