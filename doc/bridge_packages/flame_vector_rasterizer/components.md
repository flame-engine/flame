# Components


## HasVectorRasterizer

`HasVectorRasterizer` goes on a `FlameGame` with any world, such as a `Forge2DGame` with its
`Forge2DWorld`, or a `FlameGame<MyWorld>`.

`rasterizerGpu`, overridden on the game, picks vector_rasterizer's GPU renderer.
`VectorRasterizerBackend.mesh`, the mesh renderer, is the default. `VectorRasterizerBackend.gpu`
picks the atlas renderer, which rasterizes the SVGs each frame, and whose edges have the core's
exact coverage. For the canvas renderer, set `VectorRasterizer.forceCanvas` instead. The game's SVGs
should be loaded for the same renderer (`RasterizerSvg.load(..., gpu:)`): one loaded for another
renderer draws its paths with `dart:ui` instead, which ends the run, and warns once in debug builds.

Other members tune the renderer. The game reads `rasterizerGpu`, `rasterizerMeshSamples` and
`rasterizerSlots` once, when it creates the renderer:

- `rasterizerMeshSamples` is the mesh renderer's samples per pixel, 4 or 1. With 4 (the default) it
  antialiases edges with MSAA, if the device supports offscreen MSAA. With 1, it draws them
  aliased, which costs less GPU time if many SVGs overlap.
- `rasterizerSlots` is the number of frames in flight, 2 by default. Each one costs its own atlas
  pages or targets. An app that captures the game's frames after they're drawn, such as with
  `RepaintBoundary.toImage`, needs 3.
- `rasterizeCurves`, a field that's true by default, makes the atlas renderer draw curves as
  quadratics rather than line segments; the mesh renderer ignores it.


## RasterizerSvg

`RasterizerSvg.load`'s optional `maxSize` is the largest size, in device pixels, at which the game
draws the SVG's longer side. It defaults to the view's longer side, for a full-screen SVG.
Pass the largest size the game draws it at, such as its component's longer side times
the camera's largest zoom and the device pixel ratio:
`RasterizerSvg.load('assets/coin.svg', maxSize: 64 * 4 * ratio)`.

The mesh renderer flattens the SVG's curves once, for that size, to within 1/4 of a pixel. It then
draws the same triangles at every size, with no level of detail. Drawn larger, the curves show their
segments. Drawn far smaller, each pixel pays for many triangles.


## RasterizerSvgComponent

`RasterizerSvgComponent` is a `PositionComponent` that draws its SVG's viewBox stretched to its
size, as `SpriteComponent` draws a sprite. Its size defaults to the SVG's. Its name doesn't clash
with flame_svg's `SvgComponent`, so a game can import both packages without a prefix. Any component
can also draw an SVG from its own `render`, with `svg.render(canvas, size)`.


## SvgHitbox

`SvgHitbox(svg.outline, size: size)` is a Flame `PathHitbox` in the shape of the SVG's paths, for
collisions that follow them rather than the SVG's rectangle: add it to the `RasterizerSvgComponent`.
The hitbox stretches to the component's size, as the SVG does (also when that size changes).

- `svg.outline`, vector_rasterizer's `SvgOutline`, holds the SVG's paths. The first time it's read,
  it parses them in Dart, whatever the renderer.
- Filled paths collide over their area. Paths that are only stroked collide along the middle of the
  stroke, and their open contours don't collide at all.
- Holes collide as if filled, such as a ring's, or those that an even-odd fill leaves.
- Pass `size`, the component's size: the hitbox samples its polygons every `sampling` in those
  units. Without it, it samples in the SVG's units, which is too coarse for an SVG drawn larger than
  its viewBox.
- Hitboxes made from the same outline at the same size share their polygons. The outline keeps the
  polygons of its last 8 sizes, so a game can make hitboxes over and over at almost no cost, e.g.
  when spawning multiple, different-sized enemies in a swarm.
- Compared with a `PathHitbox` given the same polygons, it's made and moved several times faster,
  and it takes a fraction of the memory until it first collides: it computes its bounding box from
  4 corners, and transforms its polygons only when its box overlaps another's.


## Paints and effects

`RasterizerSvgComponent` has Flame's `HasPaint`, so `OpacityEffect`, `ColorEffect` and `HueEffect`
work on it, as does its `paint:` argument. Any component can pass a paint with
`svg.render(canvas, size, overridePaint: paint)`:

- Its opacity fades each of the SVG's paths, so paths that overlap show through each other, unlike
  in a sprite. Components that differ only by opacity share a run, so fading many costs next to
  nothing.
- Its tint (`tint`, `ColorEffect`) and hue (`HueEffect`) filter each of the SVG's paths, to the
  colors a sprite's pixels would get. Components that differ only by tint/hue share a run too, so
  tinting many costs next to nothing.
- `RasterizerSvgComponent` makes those filters with `VectorRasterizerColorTransform`, the only
  filters flame_vector_rasterizer can read back. Another paint can take one too, such as a grayscale
  matrix: `paint.colorFilter = VectorRasterizerColorTransform.matrix(…)!.filter`. A component of
  your own with `HasPaint` that draws with `svg.render` can create its tint and hue the same way
  with the `ColorTransformEffects` mixin.
- Setting the hue costs about 2-4 times as much as on a plain Flame component, as it sets the
  filters twice. That matters only for many components whose hue changes each frame, as with a
  `HueEffect`.
- A matrix results, such as a hue's, are clamped per path. Along the antialiased edges between
  paths, that differs from a sprite for "large" hues; by contrast, a tint is exact.
- The paint other fields apply to the run's image as to a sprite: other color filters (such as
  `modulate`, which changes alpha), an image filter (such as a blur), a blend mode, and inverted
  colors. Each different one starts a new run.


## RasterizerPathComponent

`RasterizerPathComponent` is a Flame `PathComponent` drawn in the game's runs, as
`RasterizerSvgComponent`s are. It takes `PathComponent`'s parameters, and a `maxSize`. It draws as
an SVG of its path would, with one `<path>` per paint layer, such as
`RasterizerPathComponent(path: star, paintLayers: [fill, outline], scale: Vector2.all(2))`. The
first time it's drawn, it imports its path, with its paint layers, for the game's renderer. Its
polygons and `containsPoint` are `PathComponent`'s.

- Its `maxSize` is the largest size, in device pixels, at which the game draws its path longer
  side, as for `RasterizerSvg.load`: the path longer side times its scale, the camera's largest
  zoom and the device pixel ratio.
- Its path must not change: the GPU renderers flatten it once (see [vector_rasterizer's
  README](https://pub.dev/packages/vector_rasterizer#paths)).
- Sampling its polygons can cost more than the rest of its construction, up to milliseconds for a
  complex path. Components of one path share that work when each gets the same path and polygons
  from one `polygons = path.toPolygons()`.
- Components made with the same `Path` object share an import while they draw it for the same
  renderer, with the same `maxSize`, glow and paint layers. Without paint layers, their paints
  must also match in the fields that draw as a layer's. Creating a shape's components from one
  path and sizing them with `scale` costs only one import.
- Its paint layers are the content, as an SVG's paths are. Changing a layer imports the path
  again, without flattening it again. It applies a layer's own color filter (if
  `VectorRasterizerColorTransform` created it) to the layer's color.
- The component draws its `paint` over the layers, as a `RasterizerSvgComponent` does over its SVG.
  `OpacityEffect`, `ColorEffect`, `HueEffect` and `tint` fade and filter each layer in the run,
  with no new import, so faded and tinted components share runs and imports. The paint other
  fields apply to an image, which *does* start a run.
- Without paint layers, its paint does both jobs. Its color's RGB, style, strokes, antialiasing
  and shader are the content. Its alpha and other fields are drawn over it. So setting its color to
  another RGB imports the path again; to animate its color, tint it, as a `ColorEffect` does, which
  doesn't.
- This *differs* from Flame's `PathComponent`, which doesn't draw its `paint` when it has paint
  layers. Effects show on it with layers, and `hue` leaves the layers' own filters alone. Fade it
  with an `OpacityEffect` on the component, rather than on `opacityProviderOfList()`, which fades
  its layers and its paint, and imports the path each frame. For the same reason, its `paint` must
  not also be one of its paint layers (debug builds assert it).
- `glow: VectorRasterizerGlow(radius)` adds a neon glow around its path: a halo, and a near-white
  core down its strokes. The glow is made at import, so its opacity and tint follow the component's.
  Only the mesh renderer draws it: the atlas and canvas renderers draw the path without the glow.
- When the GPU renderers can't draw a layer (vector_rasterizer's `VectorRasterizerScene.canDraw`),
  such as one with another color filter, a shader, or a hairline stroke, the component draws its
  layers with `Canvas.drawPath`, as Flame's does, with its `paint` over them. That ends the run.


## RasterizerPolygonsComponent

`RasterizerPolygonsComponent` draws a `VectorRasterizerPolygons` (vector_rasterizer's shape made of
polygons) the way a `RasterizerPathComponent` without paint layers draws a path. Use it for shapes
that a game rebuilds often, such as every frame, by setting its `polygons`. The GPU renderers draw
polygons without flattening them into lines, and the component doesn't make hit-test polygons, as
Flame's `PathComponent` does. Its size is the size of the polygons' bounds, and follows them when
they're set. Setting its color to another RGB imports the polygons again, as for a
`RasterizerPathComponent`.

With `separate: true`, the mesh renderer fills each polygon on its own instead of filling their
union. That's much faster, but where polygons overlap, the overlap shows through an opacity (see
[vector_rasterizer's
README](https://pub.dev/packages/vector_rasterizer#paths)).

Components made with the same polygons share one import. It draws with its paint alone and ignores
paint layers, with a debug warning: for layers, draw the polygons' `path` with a
`RasterizerPathComponent`.


## RasterizerWidgetComponent

`RasterizerWidgetComponent` is a Flame `WidgetComponent` that also paints its widget in a game with
`HasVectorRasterizer`. Flame paints a widget only into the game's own canvas, so once the renderer is
ready, a plain `WidgetComponent` paints nothing and gets no taps. Like any other draw, the widget
ends the run.
