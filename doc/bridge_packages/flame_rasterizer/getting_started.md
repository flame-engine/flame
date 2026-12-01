# Getting Started

flame_rasterizer draws a game's SVGs and paths with the
[rasterizer_gpu](https://github.com/adario/rasterizer_flutter/tree/main/rasterizer_gpu) renderers.

The `HasRasterizer` mixin on `FlameGame` draws SVGs and paths with the mesh renderer by default.
This imports each SVG or path once into triangles that stay resident on the GPU. Each frame
sends only the components' transforms, so its CPU cost doesn't depend on how many paths the
SVGs have. Consecutive vector components form a *run*, which the renderer draws as a single image
at its place in the paint order. The rendering occurs at device resolution using the camera
transform, so vectors are sharp at any zoom.

The package's
[example](https://github.com/flame-engine/flame/tree/main/packages/flame_rasterizer/example) draws
an SVG with a `RasterizerSvgComponent`, and from a component's own `render`.


## Installation

rasterizer_gpu isn't on pub.dev yet and neither is flame_rasterizer. Add it from Flame's repository:

```yaml
dependencies:
  flame_rasterizer:
    git:
      url: https://github.com/flame-engine/flame
      path: packages/flame_rasterizer
      ref: main # or a commit, to pin it
```

It needs Flutter 3.47 or later. rasterizer_gpu's build hook builds its C++ core with the toolchain
that Flutter's own setup installs for each platform. It builds no native code for the web.


## Setup

The [rasterizer_gpu](https://github.com/adario/rasterizer_flutter/tree/main/rasterizer_gpu) library
uses Flutter GPU, which must be enabled in the app on most platforms:

- **iOS and macOS:** add a Boolean `FLTEnableFlutterGPU` property in the app's `Info.plist`.
- **Linux:** `fl_dart_project_set_enable_flutter_gpu` in the app's runner,
  `linux/runner/my_application.cc`.
- **Windows:** `project.set_enable_flutter_gpu(true)` in the app's runner,
  `windows/runner/main.cpp`.
- **Android:** nothing to set up; API 24 or later. Below API 29, where Flutter doesn't use
  Impeller, and on 32-bit devices, the Canvas renderer draws.
- **Web:** nothing to set up. Only the Canvas renderer draws, as the web has no Flutter GPU. With
  CanvasKit, which JavaScript builds use, a vector component under a clip, or drawn with a color
  filter or blend mode of its own, may not draw, as CanvasKit can report the clip's bounds as
  empty. WebAssembly builds (`flutter build web --wasm`) draw it.

The GPU renderer draws from the game's first frame; on OpenGL ES, used on some Android devices,
as well as on Linux and Windows, creating the game's renderer also compiles its shaders (once,
see [rasterizer_gpu's
README](https://github.com/adario/rasterizer_flutter/blob/main/rasterizer_gpu/README.md#opengl-es)).
`rasterizerReady` completes once they've compiled. This allows a game that awaits it in `onLoad`
to show `GameWidget`'s `loadingBuilder` meanwhile, so its first frame doesn't wait for the shaders.
If the shaders haven't compiled within `RasterizerGpu.warmUpTimeout` (5s by default), the Canvas
renderer draws instead. To always draw with the Canvas renderer on OpenGL ES,
set `RasterizerGpu.allowOpenGles` to `false` before `runApp`.

Where the game's GPU renderer isn't supported (`RasterizerGpu.of(RasterizerBackend.mesh).support`
for the mesh renderer), the Canvas renderer draws instead: debug and profile builds print a
message specifying why. The Canvas renderer draws each run's paths into the game's Canvas, with
no GPU image. To use it everywhere, set `RasterizerGpu.forceCanvas` *before* loading the game's
SVGs.


## Use

```dart
class MyGame extends FlameGame with HasRasterizer {
  @override
  Future<void> onLoad() async {
    // The asset's full path, as Flame.assets loads it. Any number of
    // components can share the SVG.
    final coin = await RasterizerSvg.load('assets/coin.svg');
    world.addAll([
      for (final p in positions)
        RasterizerSvgComponent(
          svg: coin,
          position: p,
          size: Vector2.all(64),
          anchor: Anchor.center,
        ),
    ]);
    // Optional: otherwise the vectors appear once the renderer is ready.
    // Meanwhile, GameWidget's loadingBuilder shows.
    await rasterizerReady;
  }
}
```

[Components](components.md) covers each of flame_rasterizer's classes, and
[Rendering](rendering.md) how the game draws them, what that costs, and its limits.
