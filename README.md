# rasterizer_flutter

**This repository is archived.** Its example app, the Flame components drawn with
[vector_rasterizer](https://pub.dev/packages/vector_rasterizer), has moved to
[adario/flame_vector_graphics](https://github.com/adario/flame_vector_graphics).

The two packages that started here, as rasterizer_gpu and flame_rasterizer, live elsewhere:

- **vector_rasterizer**, formerly rasterizer_gpu, is on [pub.dev](https://pub.dev/packages/vector_rasterizer), from
  [bluefireteam/vector_rasterizer](https://github.com/bluefireteam/vector_rasterizer).
- **flame_vector_rasterizer**, formerly flame_rasterizer, is a Flame bridge package proposed in
  [Flame PR #4289](https://github.com/flame-engine/flame/pull/4289).

## Repository

```
example/      the example app, as it was when it moved
tool/         device_tests.py, which runs the example's integration tests across devices, and follow.py
.github/      the workflows: the web build deployed to GitHub Pages, and the Windows build
archived/     the repository as it was before the packages moved, with its own README
```

## Licences

This repository: MIT, © 2026 Dario Accornero (`LICENSE`). Some of the example's SVGs are under their own licences, the
Ghostscript tiger under the AGPL: see `THIRD_PARTY_NOTICES.md`.
