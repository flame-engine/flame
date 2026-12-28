import 'dart:ui';

import 'package:flame/cache.dart';
import 'package:flame/components.dart';
import 'package:flame/extensions.dart';
import 'package:flame_tiled/src/extensions.dart';
import 'package:flame_tiled/src/renderable_layers/group_layer.dart';
import 'package:flame_tiled/src/renderable_layers/image_layer.dart';
import 'package:flame_tiled/src/renderable_layers/object_layer.dart';
import 'package:flame_tiled/src/renderable_layers/tile_layers/tile_layer.dart';
import 'package:flame_tiled/src/tile_animation.dart';
import 'package:flame_tiled/src/tile_atlas.dart';
import 'package:flame_tiled/src/tiled_component.dart';
import 'package:meta/meta.dart';
import 'package:tiled/tiled.dart';

/// {@template renderable_layer}
/// A component that renders a single Tiled [Layer].
///
/// Every layer of a map is a [RenderableLayer] in the component tree of the
/// map, nested in the same order and hierarchy as in Tiled. This means that
/// components added to a layer are rendered right after that layer, and thus
/// underneath any layer that comes later in the map. Use this to draw sprites
/// between the layers of a map, for example a player that walks behind the
/// foreground:
///
/// ```dart
/// final layer = tiledComponent.tileMap.getRenderableLayer('Ground');
/// layer?.add(player);
/// ```
///
/// The [position] of a layer is the sum of the layer's offset ([offsetX] and
/// [offsetY]) and the parallax displacement for the current camera view. It
/// is recalculated whenever the map is rendered, so move a layer by changing
/// [offsetX] and [offsetY] instead of [position].
/// {@endtemplate}
abstract class RenderableLayer<T extends Layer>({
  /// The Tiled layer that this component renders.
  required final T layer,

  /// The map that [layer] belongs to.
  required final TiledMap map,

  /// The target size for each tile of the map.
  required final Vector2 destTileSize,
  FilterQuality? filterQuality,
}) extends PositionComponent {
  /// The [FilterQuality] that should be used by all the layers.
  final FilterQuality filterQuality = filterQuality ?? FilterQuality.none;

  /// The horizontal offset of this layer, relative to its parent, scaled to
  /// [destTileSize].
  late double offsetX = layer.offsetX * scaleX;

  /// The vertical offset of this layer, relative to its parent, scaled to
  /// [destTileSize].
  late double offsetY = layer.offsetY * scaleY;

  /// {@macro renderable_layer}
  this {
    position.setValues(offsetX, offsetY);
  }

  /// [load] is a factory method to create [RenderableLayer] by type of [layer].
  @internal
  static Future<RenderableLayer> load({
    required Layer layer,
    required TiledMap map,
    required Vector2 destTileSize,
    required Map<Tile, TileFrames> animationFrames,
    required TiledAtlas atlas,
    required Paint Function(double opacity) layerPaintFactory,
    int? chunkSize,
    bool renderTileObjects = false,
    FilterQuality? filterQuality,
    bool? ignoreFlip,
    Images? images,
    String? package,
    String imagesDirectory = 'assets/images/',
  }) async {
    if (layer is TileLayer) {
      return FlameTileLayer.load(
        layer: layer,
        map: map,
        destTileSize: destTileSize,
        animationFrames: animationFrames,
        atlas: atlas.clone(),
        ignoreFlip: ignoreFlip,
        filterQuality: filterQuality,
        layerPaintFactory: layerPaintFactory,
        chunkSize: chunkSize,
      );
    } else if (layer is ImageLayer) {
      return await FlameImageLayer.load(
        layer: layer,
        map: map,
        destTileSize: destTileSize,
        filterQuality: filterQuality,
        images: images,
        package: package,
        imagesDirectory: imagesDirectory,
      );
    } else if (layer is ObjectGroup) {
      return ObjectLayer(
        layer: layer,
        map: map,
        destTileSize: destTileSize,
        tiledAtlas: renderTileObjects ? atlas.clone() : atlas,
        animationFrames: animationFrames,
        ignoreFlip: ignoreFlip ?? false,
        layerPaintFactory: layerPaintFactory,
        renderTileObjects: renderTileObjects,
        filterQuality: filterQuality,
      );
    } else if (layer is Group) {
      return GroupLayer(
        layer: layer,
        map: map,
        destTileSize: destTileSize,
        filterQuality: filterQuality,
      );
    }

    return UnsupportedLayer(
      layer: layer,
      map: map,
      destTileSize: destTileSize,
    );
  }

  /// The group layer that this layer is nested in, if any.
  RenderableLayer<Group>? get parentLayer {
    final parent = this.parent;
    return parent is RenderableLayer<Group> ? parent : null;
  }

  /// Whether this layer, and the components added to it, are rendered.
  ///
  /// Reflects [Layer.visible], so it can be changed at runtime through
  /// `RenderableTiledMap.setLayerVisibility`.
  bool get visible => layer.visible;

  /// Rebuilds the cached rendering data of this layer.
  void refreshCache();

  double get scaleX => destTileSize.x / map.tileWidth;
  double get scaleY => destTileSize.y / map.tileHeight;

  /// The effective opacity of this layer, which is its own opacity multiplied
  /// by the opacity of all its parent layers.
  double get opacity => layer.opacity * (parentLayer?.opacity ?? 1);

  set opacity(double value) {
    layer.opacity = value;
    onOpacityChanged();
  }

  /// Called after [opacity] is changed.
  ///
  /// Override to react to opacity updates (e.g. to rebuild a cached paint).
  /// When overriding inside a container layer, propagate the call to children
  /// so that descendant layers with cached paints are also updated.
  @protected
  void onOpacityChanged() {}

  /// The effective tint color of this layer, which is its own tint color
  /// multiplied by the tint colors of all its parent layers, or null when none
  /// of them has one.
  ///
  /// The tint that a layer is drawn with is resolved the first time that it is
  /// needed, so changing [Layer.tintColor] after that does not affect how the
  /// layer is rendered.
  Color? get tintColor {
    final own = layer.tintColor?.toColor();
    final inherited = parentLayer?.tintColor;
    if (own == null || inherited == null) {
      return own ?? inherited;
    }
    return Color.from(
      alpha: own.a * inherited.a,
      red: own.r * inherited.r,
      green: own.g * inherited.g,
      blue: own.b * inherited.b,
    );
  }

  /// The filter that multiplies what this layer draws by its [tintColor], or
  /// null when it is not tinted.
  @protected
  ColorFilter? get tintFilter {
    final tintColor = this.tintColor;
    return tintColor == null
        ? null
        : ColorFilter.mode(tintColor, BlendMode.modulate);
  }

  late final ColorFilter? _tintFilter = tintFilter;

  /// The paint of a tinted layer, which is reused when the opacity changes.
  late final Paint _tintedPaint = Paint()..colorFilter = _tintFilter;

  /// The paint of the [layerPaintFactory], with the tint of this layer added to
  /// it unless that paint already has a color filter.
  @protected
  Paint resolveLayerPaint(Paint Function(double opacity) layerPaintFactory) {
    final paint = layerPaintFactory(opacity);
    if (_tintFilter == null || paint.colorFilter != null) {
      return paint;
    }
    // The factory can return the same paint for every layer, so its properties
    // are copied instead of adding the tint to it. The stroke properties are
    // left out, since they don't affect images.
    return _tintedPaint
      ..color = paint.color
      ..blendMode = paint.blendMode
      ..filterQuality = paint.filterQuality
      ..isAntiAlias = paint.isAntiAlias
      ..invertColors = paint.invertColors
      ..maskFilter = paint.maskFilter
      ..imageFilter = paint.imageFilter
      ..shader = paint.shader;
  }

  /// The effective horizontal parallax factor of this layer, which is its own
  /// factor multiplied by the factors of all its parent layers.
  double get parallaxX => layer.parallaxX * (parentLayer?.parallaxX ?? 1);

  /// The effective vertical parallax factor of this layer, which is its own
  /// factor multiplied by the factors of all its parent layers.
  double get parallaxY => layer.parallaxY * (parentLayer?.parallaxY ?? 1);

  /// The area of this layer, in its local coordinates, that is currently
  /// visible through the camera, or the area of the map when the map is
  /// rendered without a camera.
  Rect get visibleRect => _visibleRect ??= _mapRect;
  Rect? _visibleRect;

  /// Whether [visibleRect] is the view of the camera that renders this layer,
  /// see [updateView].
  bool _canCull = false;

  /// The area that this layer can limit its rendering to, or null if it has to
  /// render everything.
  @protected
  Rect? get cullRect => _canCull ? visibleRect : null;

  Rect get _mapRect {
    final size = TiledComponent.computeSize(
      map.orientation,
      destTileSize,
      map.tileWidth,
      map.tileHeight,
      map.width,
      map.height,
      map.staggerAxis,
      map.hexSideLength ?? 0,
      map.staggerIndex,
    );
    return Rect.fromLTWH(0, 0, size.x, size.y);
  }

  /// Positions this layer for the current view of the camera, following the
  /// parallax scrolling rules of Tiled.
  ///
  /// [viewCenter] is the point of the map that is in the center of the view.
  /// A layer is displaced from its offset by `viewCenter * (1 - parallax)`, so
  /// that a layer with a parallax factor of 0 stays fixed on the screen and a
  /// layer with a factor of 1 scrolls together with the map. When the map is
  /// rendered without a camera, [viewCenter] is zero and the layer sits at its
  /// offset.
  ///
  /// [visibleRect] is the visible area of the map, in the local coordinates of
  /// the parent of this layer.
  ///
  /// See https://doc.mapeditor.org/en/latest/manual/layers/#parallax-scrolling-factor
  ///
  /// [canCull] is true when [visibleRect] is the view of the camera that is
  /// rendering the map, so that the layer can skip what is outside of it. It is
  /// false when the map is rendered without a camera, in which case
  /// [visibleRect] is the area of the map, and when the map is not rendered
  /// through the camera that [visibleRect] comes from, like a map in the
  /// viewport of a camera or added directly to the game.
  @internal
  @mustCallSuper
  void updateView(
    Vector2 viewCenter,
    Rect visibleRect, {
    bool canCull = true,
  }) {
    _canCull = canCull;
    final parentParallaxX = parentLayer?.parallaxX ?? 1;
    final parentParallaxY = parentLayer?.parallaxY ?? 1;
    final x = offsetX + viewCenter.x * parentParallaxX * (1 - layer.parallaxX);
    final y = offsetY + viewCenter.y * parentParallaxY * (1 - layer.parallaxY);
    if (position.x != x || position.y != y) {
      position.setValues(x, y);
    }
    _visibleRect = visibleRect.shift(Offset(-x, -y));
  }

  @override
  void renderTree(Canvas canvas) {
    if (!visible) {
      return;
    }
    super.renderTree(canvas);
  }
}

/// A [RenderableLayer] for a layer type that this package cannot render.
///
/// It is still added to the component tree so that its offset and parallax
/// factor propagate to any components that are added to it.
@internal
class UnsupportedLayer({
  required super.layer,
  required super.map,
  required super.destTileSize,
}) extends RenderableLayer {
  @override
  void refreshCache() {}
}
