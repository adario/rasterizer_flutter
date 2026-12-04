# rasterizer_flutter

The example app of [flame_vector_rasterizer](https://github.com/adario/flame/tree/feat/flame-rasterizer/packages/flame_vector_rasterizer),
Flame components drawn with [vector_rasterizer](https://pub.dev/packages/vector_rasterizer), a GPU vector renderer for
Flutter. Try it on the web: https://adario.github.io/rasterizer_flutter/ (drawn with the canvas renderer, the only one
there).

The two packages started in this repository, as rasterizer_gpu and flame_rasterizer, and now live elsewhere:

- **vector_rasterizer**, formerly rasterizer_gpu, is on [pub.dev](https://pub.dev/packages/vector_rasterizer), from
  [bluefireteam/vector_rasterizer](https://github.com/bluefireteam/vector_rasterizer).
- **flame_vector_rasterizer**, formerly flame_rasterizer, is a Flame bridge package proposed in
  [Flame PR #4289](https://github.com/flame-engine/flame/pull/4289). Until it's merged, it lives on the
  `feat/flame-rasterizer` branch of [adario/flame](https://github.com/adario/flame), from which the example gets it.

## The example

[example](example) is a Widgetbook of SVG examples and games, laid out like Flame's examples. In each use case, a knob
picks what draws them: vector_rasterizer's mesh, atlas or canvas renderer, or flame_svg.

- a ring of up to 500 SVGs;
- SVGs that collide through `SvgHitbox`es;
- SVGs, or their outlines as paths, tinted while they collide;
- SVG bodies in a `Forge2DGame`, which collide as the convex pieces of their outlines;
- three games: a shooter drawn with SVGs, a tube shooter drawn with paths, and a pinball with SVG bodies.

Each has live Zoom and Speed knobs, and a status bar with frame times and the renderer's numbers. Run it from `example/`
with `flutter run -d <device>`. [Its README](example/README.md) covers the platforms, the games on their own, and the
tests.

## Repository

```
example/      the example app
tool/         device_tests.py, which runs the example's integration tests across devices, and follow.py
.github/      the workflows: the web build deployed to GitHub Pages, and the Windows build
archived/     the repository as it was before the packages moved, with its own README
```

## Licences

This repository: MIT, © 2026 Dario Accornero (`LICENSE`). Some of the example's SVGs are under their own licences, the
Ghostscript tiger under the AGPL: see `THIRD_PARTY_NOTICES.md`.
