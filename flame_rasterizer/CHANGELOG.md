# Changelog

## Unreleased

- Added `RasterizerPolygonsComponent`, which draws a `RasterizerPolygons`: a
  shape made of polygons that the GPU renderers draw without flattening it
  into lines. Use it for shapes that a game rebuilds every frame.
- `SvgHitbox` follows its parent's size when that size changes in place, as
  a `SizeEffect` changes it. It used to follow only a new size assigned to
  `size`.
- When creating the GPU renderer fails, a `HasRasterizer` game falls back to
  the canvas renderer, with a debug message. It used to draw no vector
  content at all. A renderer created while the game is removed is now
  disposed of too.
- After a game's renderer falls back to the canvas renderer, as when its GPU
  renderer timed out while compiling its shaders, `RasterizerSvg`s loaded
  for the GPU renderer draw an import made for the canvas renderer, and path
  and polygons components import their shapes again for it. They used to
  throw at every frame.
- Added `RasterizerWidgetComponent`, a Flame `WidgetComponent` that also
  paints its widget in a game with `HasRasterizer`. A plain
  `WidgetComponent` paints nothing there once the renderer is ready, and
  gets no taps: Flame paints widgets only into the game's own canvas. Such a
  game now prints a debug warning when one is mounted.
- A `RasterizerSvg` with neither a viewBox nor a size loads on the web,
  draws into snapshots and after a fallback to the canvas renderer, and has
  an `outline` for an `SvgHitbox`, with its paths' bounds as its rect. These
  used to throw, or draw nothing.
- `ColorTransformEffects` is exported, so a component of your own with
  `HasPaint` that draws with `RasterizerSvg.render` can tint and hue its
  paths as `RasterizerSvgComponent` does.
- `RasterizerPolygonsComponent` documents that it ignores paint layers, and
  prints a debug warning the first time a component has some.
- `RasterizerPathComponent` takes Flame's `polygons:`, so components of one
  path can share the work of sampling it into polygons, which for a complex
  path costs most of the component's construction.
- A path or polygons component moved to another parent keeps its import. It
  used to free it, and import its shape again in the next frame, which for
  a complex path with the mesh renderer can take several frames' time.
- Into a canvas that isn't the game's, such as a snapshot's, a
  `RasterizerSvg` or a path component whose paint has a blend mode such as
  srcIn changes only the pixels around what it paints. It used to clear the
  canvas's whole clip.

## 0.0.1

- Initial release.
