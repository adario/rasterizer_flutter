# Getting Started

flame_rasterizer draws a game's SVGs and paths with
[rasterizer_gpu](https://github.com/adario/rasterizer_flutter/tree/main/rasterizer_gpu)'s renderers.

A game with `HasRasterizer` draws its SVGs and paths with rasterizer_gpu's mesh renderer by default.
The mesh renderer imports each SVG or path once, into triangles that stay on the GPU. Each frame
then sends only the components' transforms, so its CPU cost doesn't depend on how many paths the
SVGs have. Consecutive vector components form a run, which the renderer draws as one image, at its
place in the paint order. It renders that image at the device's resolution, under the camera's
transform, so vectors stay sharp at any zoom.

The [example](../example)'s Svg Renderers use case draws a ring of up to 500 SVGs with
rasterizer_gpu's mesh, atlas or canvas renderer, or with flame_svg, side by side.


## Installation

rasterizer_gpu isn't on pub.dev yet, so neither is flame_rasterizer. Add it from this repository:

```yaml
dependencies:
  flame_rasterizer:
    git:
      url: https://github.com/adario/rasterizer_flutter
      path: flame_rasterizer
```

flame_rasterizer needs Flame's main branch (`flame: ^2.0.0-dev.1`) for `SvgHitbox`. So the game
overrides `flame`, and `flame_svg` if it uses it, with Flame's GitHub repository, as this
repository's root `pubspec.yaml` does.

rasterizer_gpu's build hook builds its C++ core with the toolchain that Flutter's own setup installs
for each platform. It builds no native code for the web.


## Setup

The app turns on Flutter GPU as rasterizer_gpu asks (see [its
README](https://github.com/adario/rasterizer_flutter/blob/main/rasterizer_gpu/README.md#app-setup)):

- **iOS and macOS:** `FLTEnableFlutterGPU` in the app's `Info.plist`.
- **Linux:** `fl_dart_project_set_enable_flutter_gpu` in the app's runner,
  `linux/runner/my_application.cc`.
- **Windows:** `project.set_enable_flutter_gpu(true)` in the app's runner,
  `windows/runner/main.cpp`.
- **Android:** nothing to set up.
- **Web:** nothing to set up. The canvas renderer draws there.

On OpenGL ES, which some Android devices and all of Linux and Windows use, the GPU renderer draws
from the game's first frame, as elsewhere. There, creating the game's renderer compiles its shaders,
once (see [rasterizer_gpu's
README](https://github.com/adario/rasterizer_flutter/blob/main/rasterizer_gpu/README.md#opengl-es)).
`rasterizerReady` completes once they've compiled. So a game that awaits it in `onLoad` shows
`GameWidget`'s `loadingBuilder` meanwhile, and its first frame doesn't wait for the shaders. If they
haven't compiled within `RasterizerGpu.warmUpTimeout`, 5 s by default, the canvas renderer draws
instead. To draw with the canvas renderer on OpenGL ES, set `RasterizerGpu.allowOpenGles` to false
before `runApp`.

Where the game's GPU renderer isn't supported (`RasterizerGpu.of(RasterizerBackend.mesh).support`
for the mesh renderer), the canvas renderer draws instead, and debug and profile builds print a
message that says why. The canvas renderer draws each run's paths straight into the game's canvas,
with no GPU image. To use it everywhere, set `RasterizerGpu.forceCanvas` before loading the game's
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
