# Changelog

## Unreleased

- Added `RasterizerPolygons`, a shape made of polygons. A scene draws it as
  it draws a path, but the GPU renderers don't need to flatten it into
  lines first. `RasterizerScene.fromPolygons` makes a scene of them. With
  `separate: true`, the mesh renderer fills each polygon on its own instead
  of filling their union, and fills a convex polygon as a fan of triangles.
- `RasterizerCanvas.drawWithPaint`'s `bounds` can return null, which leaves
  the paint's layer unbounded, as for an image or mask filter of the paint.
  So content with a blur in its own paints, whose extent isn't known, keeps
  all of its blur.
- The mesh renderer draws an opaque scene's entries in fewer draws. It used
  to start a new draw whenever entries switched between full and partial
  opacity. Now it draws them together, blended, and gives an unblended draw
  of their own only to 8 or more consecutive entries at full opacity. So a
  star field of one scene at many opacities takes a few draws instead of
  one for each change. This applies to scenes without strokes or gradients.
- The mesh renderer imports paths and polygons with many small contours a
  third faster. It now reserves room for each contour's points once,
  instead of growing them as it reads them.
- The GPU renderer groups a run's entries into parts without slowing down
  quadratically when many of its parts span the same columns, as with
  entries stacked in a column. It compared each entry with every such part,
  and now finds the ones it overlaps by binary search.
- A canvas run drawn with a paint works out which entries paint in the
  viewport once, instead of once for its layer's bounds and again to draw.
- The GPU renderer's depth textures are transient, so GPUs that render in
  tiles, such as Apple's and most mobile ones, keep them in tile memory
  only. That saves 5 bytes a pixel of each page on Metal.
- On iOS and macOS, the GPU renderers no longer zero each new target
  texture, which only Vulkan needs. Each target took milliseconds more to
  make, and the mesh renderer makes its runs' targets again whenever the
  viewport changes size, as while a window is resized.

- The GPU renderers draw on Windows too, on Impeller's OpenGL ES through
  ANGLE, where the app's runner turns Flutter GPU on. The build hook builds
  the native library there with MSVC. Not tested on Windows yet.
- **Breaking:** on OpenGL ES, the GPU renderers draw from the first frame,
  as on Metal and Vulkan, with no self-test, and no canvas renderer before a
  switch. `RasterizerGpu.allowOpenGles` is on by default: turned off, the
  canvas renderer draws there. Each renderer compiles its pipelines when
  it's created. A format probe checks that the GPU renderer draws right
  when it accumulates in r32Float, and otherwise makes it accumulate in
  r16g16b16a16Float, which the probe then checks too. Where Flutter GPU
  can't make textures 4096 pixels wide, support is the new
  `RasterizerSupport.smallTextures`, and the canvas renderer draws.
- On OpenGL ES, `RasterizerRenderer.create` completes once the renderer's
  pipelines have compiled on the raster thread too, so its first frame no
  longer pays for them, and an app can show a loader until then.
- **Breaking:** removed with the self-tests: `RasterizerGpu.initialize`,
  `initialized`, `settledBackend`, `rememberSelfTest`, `probationFrames`,
  `onProbation`, `forgetSelfTest` and `debugCountAttempts`, and the same
  members of `RasterizerGpuBackend`. `debugFailFormatProbe`,
  `debugFormatProbe` and `debugProbeFormat` replace `debugFailSelfTest` and
  `debugSelfTest`, and `debugCheckedTextureWidth` is new. The files of
  remembered failures are no longer read or deleted. On Linux, delete them
  by hand: `rasterizer_gpu_gles.json` and `rasterizer_gpu_gles_mesh.json`,
  in `$XDG_CACHE_HOME/<executable>/`, or `~/.cache/<executable>/`. Android clears them, in the code cache, when the
  app is updated.
- `RasterizerFrame.pageSizes` holds `RasterizerPixelSize` records, with a
  named `width` and `height`, instead of positional ones.
- `RasterizerScene.fromPaths` takes `RasterizerPaintedPath` records, with a
  named `path` and `paint`, instead of positional ones.
- With CanvasKit, on the web, the canvas renderer no longer clips to its
  frame, as CanvasKit dropped some scenes drawn near the clip's edge.
- On Linux's OpenGL ES, the GPU renderers draw a run with a paint as on the
  other platforms, without the layer that cost an offscreen pass per run.
  As of Flutter 3.50.0 on Mesa's llvmpipe, Impeller no longer draws an
  image with a color filter about a pixel off there.
- SVGs read opacities, lengths and viewBoxes the same whatever the C locale.
  Under a locale whose decimal point is a comma, such as `en_DK` or `de_DE`,
  which a GTK app on Linux sets from the user's, `0.5` read as 0: translucent
  paths vanished, and lengths lost their fractions. Lengths in `em` or `ex`,
  such as `1em`, no longer read as 0 in any locale with glibc, as on Linux.
- The OpenGL ES format probe doesn't parse its SVG: it builds the scene
  that NanoSVG would parse, so it checks the GPU alone. Under such a locale,
  the self-tests it replaces failed, so the canvas renderer drew on Linux
  whatever the GPU.
- Added `RasterizerCanvas.backend`, the backend of the frame it draws into,
  which is the backend of the scenes that `drawScene` takes.
- Added `RasterizerCanvas.endRun`, which ends the current run so that what
  is then drawn straight into the wrapped canvas lands above it.
- The canvas renderer and `SvgOutline.fromSvg` read an SVG with no viewBox
  as the GPU renderers do: a missing width or height is 0, so the scene's
  rect is its paths' bounds. They used to throw for an SVG with neither a
  viewBox nor a size, and to make a missing width or height infinite.
- `RasterizerCanvas.drawWithPaint` takes `bounds`, the area its content can
  paint. Its layer is then bounded and clipped to that area, so a blend mode
  such as srcIn changes only the pixels there, as a sprite's does. Added
  `RasterizerScene.paintedBounds`, a canvas scene's area that `drawPaths`
  can paint, and `RasterizerCanvas.paintedBoundsOf`, a path's bounds grown
  to take in its stroke, to give it.
- The canvas renderer and `SvgOutline.fromSvg` read an SVG whose `style`
  sets a quoted clip path, such as `clip-path:url('#c')`. They used to throw.
- The GPU renderer keeps an atlas page that runs placed early, as those of a
  `RasterizerCanvas`, draw on in every frame. When such runs spread over
  more pages than they'd need packed together, it used to release one of
  those pages every 120 frames, and allocate it again in the next frame.
- The canvas renderer draws a run with a paint whose entries include one
  with a NaN transform. Its layer's bounds used to be NaN, which threw in
  debug builds. They now leave out the entries that paint nothing in the
  viewport, which aren't drawn.
- `RasterizerPolygons` with a vertex that isn't finite draw nothing on every
  renderer, as a path with such a point doesn't, and their `bounds` are
  `Rect.zero`. The mesh renderer used to throw for an infinite vertex, and
  the canvas scene's bounds to be infinite or to leave out a NaN vertex.
- The mesh renderer flattens a curve too large for a float, such as one with
  a control point at 1e38, without undefined behavior in its native code,
  which converted the curve's infinite or NaN segment count to an integer.
- A mesh import that runs out of memory frees the mesh it was building. It
  used to leak it.
- The `filter` of `RasterizerColorTransform.matrix` keeps the values it was
  made with. It used to keep the caller's list, so changing that list
  afterwards changed what the canvas renderer drew, but not the GPU
  renderers.
- When a canvas renderer's frame renders, the runs it didn't use let go of
  the scenes of earlier frames. They used to keep them alive, disposed of
  or not, until a frame with as many runs used them again.
- The mesh renderer places a run with an entry whose transform is so large
  that its bounds overflow to infinity, as it does with a projective entry
  whose bounds do: its bounds are the viewport. Placing the run used to
  throw.
- On OpenGL ES, `RasterizerRenderer.create` given a GPU renderer's
  `backend` throws `TimeoutException` when that renderer's pipelines don't
  compile within `RasterizerGpu.warmUpTimeout`. It used to return the canvas
  renderer, which can't draw the scenes created for that backend, while a
  second call threw `UnsupportedError`. Chosen from `gpu`, it still falls
  back to the canvas renderer.
- `RasterizerRun.add` and `addProjective` throw `StateError` for a scene
  that was disposed of, on every renderer. The GPU renderer used to throw
  later, when the frame placed or rendered the run, the mesh renderer to
  skip the scene, and the canvas renderer to draw it, recording again the
  picture that disposing of it had freed.
- `RasterizerRun.draw` throws `StateError` after its renderer is disposed
  of, on every renderer, as its frame and runs already did. A GPU run used
  to draw the images that disposing of the renderer had freed, and a canvas
  run to draw its entries.
- A glow's halo and core have their stroke's caps: a butt cap ends them at
  the line's end, and a square cap reaches past it. The core also has the
  stroke's joins, so a miter or a bevel turns it as it turns the stroke. They
  used to be round at every end, which painted the glow past a butt cap's end
  by the halo's radius, and the core round at every outer turn, past the
  stroke's bevels.
- rasterizer_gpu also works with `code_assets` 1.2.1 and
  `native_toolchain_c` 0.19.3, so it fits Flame's workspace, whose
  flutter_scene 0.23 needs `code_assets` 1.

## 0.0.1

- Initial release.
