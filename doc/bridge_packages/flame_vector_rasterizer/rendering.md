# Rendering


## How it works

When the game draws its tree, `HasRasterizer` wraps the game's canvas in a `VectorRasterizerCanvas`.
Vector components draw nothing into it: instead, each adds an entry to the current *run*, with the
canvas's transform at that point, which already includes Flame's component, parent and camera
transforms (perspective too). A *run* is a sequence of consecutive drawing operations.

Drawing anything else (e.g. sprites, text, particles) ends the run first. Then,
`VectorRasterizerCanvas` places the run, in its own target with the mesh renderer, or in the atlas
with the atlas renderer (via `VectorRasterizerRun.place` in `vector_rasterizer`); finally, it draws
its image into the real canvas. Clips, layers, and the restores that undo them end runs too, as
`VectorRasterizerCanvas` draws a run's image using the end run canvas state.

After the tree completes, the mixin renders the frame once, before Flutter rasterizes the picture
that draws the runs' images. With the Canvas renderer, each run draws its entries into the real
canvas as soon as it ends **and** there's nothing else left to render.


## Runs

Runs split only where the game draws something else between vector components, such as a sprite,
text, or a path component drawn with `Canvas.drawPath`. A clip or a layer (`saveLayer`) between
them splits runs too, and so do paints that differ by more than opacity, tint and hue. Transforms
don't split runs.

The suggested approach is giving vector components a priority above the canvas-drawn components
they don't overlap: they then draw in one run, rather than in one run each where the tree's order
puts other bodies between them.


## Costs

- **With the mesh renderer,** each run costs a render pass, and a target the size of its
  components' bounds on screen. Consecutive components that show the same SVG make one instanced
  draw. The renderer releases a target that no frame needed for 120 frames. A target whose run
  needed less than 3/4 of it for 120 frames shrinks to what the run needed. After a viewport
  change, every target shrinks to what its run needs at the end of the next 120 frames.
- **With the atlas renderer,** each run costs a rectangle of the atlas, the size of its components'
  bounds on screen. The whole frame costs one render per atlas page, usually one. Atlas pages grow
  at once to what a frame needs. They shrink after 120 frames where each frame needed less than
  half of the pages, or after a rotation or a window resize.
- **`rasterizer?.trimAtlas()`** shrinks the atlas pages to the last frame's needs at once, and frees
  the pages it didn't need. With the mesh renderer, it frees the run targets, which later frames
  make again as needed. Use it when the game knows its frames got lighter, such as during a level
  change (see [vector_rasterizer's
  README](https://github.com/bluefireteam/vector_rasterizer/blob/main/README.md)).


## Limits

- **Pictures of their own:** vector components drawn into a picture of their own, as by a
  `Snapshot`, a camera's post process or a Flame `Layer`, draw their paths there with `dart:ui`, as
  the Canvas renderer does, without a GPU image. With a GPU renderer, each SVG is first parsed in
  Dart; drawing then costs what the Canvas renderer's does, so a post process over thousands
  of SVGs is slower than the game's own canvas.
- **Perspective:** the mesh and Canvas renderers draw vector components under perspective (such as
  from a `Rotate3DDecorator`) exactly, in their run. The atlas renderer draws each one in a run of
  its own, warped. It renders the image flat, at the perspective's scale at its center, then
  resamples it: the image is a little softer than a flat one. Also, what the flat image would put
  *outside* the game's area isn't drawn, which can lose a sliver of a component turned strongly near
  the edge.
- **Off the pixel grid:** in a game placed off the device pixel grid, such as a `GameWidget` at a
  fractional offset, the GPU renderers snap the vectors to the nearest device pixel. They stay
  sharp, but up to half a pixel off from the game's other content; the Canvas renderer doesn't snap.
  Full-screen games are always on the grid.
- **Large games:** a game larger than its renderer allows (`rasterizer?.maxViewportSize`: 8192
  device pixels a side, or 4096 on OpenGL ES) has its vectors rendered at a lower pixel ratio, to
  fit. Their images are then scaled up, so they might look a little blurry.
- **Drawing differences:** no renderer applies an SVG's clip paths. Neither GPU renderer draws the
  caps of a zero-length subpath (a dot). With the mesh renderer, strokes thinner than a pixel on
  screen come out dotted. The atlas renderer draws bevel joins as miters, with its own miter limit.
  It also blends a translucent or faded stroke twice where the stroke crosses itself. See
  [vector_rasterizer's
  README](https://github.com/bluefireteam/vector_rasterizer/blob/main/README.md).
- **Changed paths:** changing a `RasterizerPathComponent`'s path after it's drawn is undefined. The
  GPU renderers keep drawing it as it was, and the Canvas renderer as it was or as it is. Use a
  new path and component for a changed shape, or use `RasterizerPolygonsComponent` instead.
