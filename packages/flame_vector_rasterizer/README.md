<!-- markdownlint-disable MD013 -->
<p align="center">
  <a href="https://flame-engine.org">
    <img alt="flame" width="200px" src="https://user-images.githubusercontent.com/6718144/101553774-3bc7b000-39ad-11eb-8a6a-de2daa31bd64.png">
  </a>
</p>

<p align="center">
Adds support to draw SVGs and paths in your <a href="https://github.com/flame-engine/flame">Flame</a> games on the GPU using the <a href="https://github.com/bluefireteam/vector_rasterizer">vector_rasterizer</a> library.
</p>

<p align="center">
  <a title="Test" href="https://github.com/flame-engine/flame/actions?query=workflow%3Acicd+branch%3Amain"><img src="https://github.com/flame-engine/flame/actions/workflows/cicd.yml/badge.svg?branch=main&event=push"/></a>
  <a title="Discord" href="https://discord.gg/pxrBmy4"><img src="https://img.shields.io/discord/509714518008528896.svg"/></a>
  <a title="Melos" href="https://github.com/invertase/melos"><img src="https://img.shields.io/badge/maintained%20with-melos-f700ff.svg"/></a>
</p>

---
<!-- markdownlint-enable MD013 -->

<!-- markdownlint-disable-next-line MD002 -->

# flame_vector_rasterizer

This package provides Flame components that draw SVGs or paths with the vector_rasterizer renderers.
The (default) mesh renderer imports each SVG or path once, converting it into triangles that stay
on the GPU, and draws each run of consecutive vector components as one image, sharp at any zoom.
Where the GPU renderers can't draw, the Canvas renderer draws instead.

Supported platforms:

| Platform | Supported |
| -------- | --------- |
| Android  | ✅        |
| iOS      | ✅        |
| macOS    | ✅        |
| Windows  | ✅        |
| Linux    | ✅        |
| Web      | ⚠️¹       |

⚠️¹ On the web, only the Canvas renderer draws, with `dart:ui`. With CanvasKit, which JavaScript
builds use, a vector component under a clip may not draw; WebAssembly builds (`--wasm`) draw
it.


## Prerequisites

vector_rasterizer isn't on pub.dev yet and neither is flame_vector_rasterizer. Add it from Flame's repository:

```yaml
dependencies:
  flame_vector_rasterizer:
    git:
      url: https://github.com/flame-engine/flame
      path: packages/flame_vector_rasterizer
      ref: main # or a commit, to pin it
```

It needs Flutter 3.47 or later.

The [vector_rasterizer](https://github.com/bluefireteam/vector_rasterizer) library
uses Flutter GPU, which must be enabled in the app on most platforms:

- **iOS and macOS:** add a Boolean `FLTEnableFlutterGPU` property in the app's `Info.plist`.
- **Linux:** `fl_dart_project_set_enable_flutter_gpu` in the app's runner,
  `linux/runner/my_application.cc`.
- **Windows:** `project.set_enable_flutter_gpu(true)` in the app's runner,
  `windows/runner/main.cpp`.
- **Android:** nothing to set up; API 24 or later. Below API 29, and on 32-bit devices, the Canvas
  renderer draws.
- **Web:** nothing to set up.

The [example](https://github.com/flame-engine/flame/tree/main/packages/flame_vector_rasterizer/example)
shows a minimal game.

More in the
[docs](https://docs.flame-engine.org/main/bridge_packages/flame_vector_rasterizer/getting_started.html).


## Contributing

Have you found a bug or have a suggestion of how to enhance flame_vector_rasterizer? Open an issue and
we will take a look at it as soon as possible.

Do you want to contribute with a PR? PRs are always welcome, just make sure to create it from the
correct branch (main) and follow the
[checklist](https://github.com/flame-engine/flame/blob/main/.github/pull_request_template.md) which
will appear when you open the PR.

For bigger changes, or if in doubt, make sure to talk about your contribution to the team. Either
via an issue, GitHub discussion, or reach out to the team using the
[Discord server](https://discord.gg/pxrBmy4).
