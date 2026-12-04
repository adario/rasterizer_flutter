import 'package:flame_rasterizer_example/commons/svg_renderers.dart';
import 'package:flame_vector_rasterizer/flame_vector_rasterizer.dart';

/// Returns the start of the status of a game with [renderer].
///
/// With flame_vector_rasterizer's GPU renderers, it names the renderer asked
/// for, with its graphics API, wherever that's supported, so that a fallback to
/// the canvas renderer fails the test. Elsewhere it names the canvas
/// renderer, and why.
String rendererStatus(SvgRenderer renderer) => switch (renderer) {
  SvgRenderer.rasterizer || SvgRenderer.rasterizerAtlas =>
    renderer.supported
        ? '${renderer.text} · '
        : 'Canvas '
              '(${VectorRasterizer.of(renderer.gpu).support.name}) · ',
  SvgRenderer.rasterizerCanvas => 'Canvas · ',
  SvgRenderer.flameSvg => 'flame_svg · ',
};
