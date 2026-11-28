# Changelog

## Unreleased

- Added `RasterizerPolygonsComponent`, which draws a `RasterizerPolygons`: a
  shape made of polygons that the GPU renderers draw without flattening it
  into lines. Use it for shapes that a game rebuilds every frame.
- `SvgHitbox` follows its parent's size when that size changes in place, as
  a `SizeEffect` changes it. It used to follow only a new size assigned to
  `size`.

## 0.0.1

- Initial release.
