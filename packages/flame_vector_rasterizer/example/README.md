# Example of rendering an SVG image with flame_vector_rasterizer

This is just a very simple example of how to render SVG content on the GPU.

Flame's repository keeps no platform folders, so make them first, such as `flutter create
--platforms=macos .`, and turn on Flutter GPU in them as [the docs'
Setup](https://docs.flame-engine.org/main/bridge_packages/flame_vector_rasterizer/getting_started.html#setup)
says: on iOS and macOS, `FLTEnableFlutterGPU` in `Info.plist`. Without it, flame_vector_rasterizer
draws with its canvas renderer.

In debug and profile builds, `flutter run --enable-flutter-gpu` turns it on instead:

```sh
flutter create --platforms=macos .
flutter run -d macos --enable-flutter-gpu
```

`assets/flame.svg` comes from [flame_extended_svg](https://github.com/adario/flame_extended_svg),
under the MIT license.
