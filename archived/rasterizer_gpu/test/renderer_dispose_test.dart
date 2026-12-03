// Checks that each renderer's runs refuse to draw once the renderer is
// disposed of, in flutter_tester on macOS. From this package's folder:
//   flutter test test/renderer_dispose_test.dart
//   flutter test --enable-impeller --enable-flutter-gpu \
//     test/renderer_dispose_test.dart
//
// A GPU run's images are disposed of with its renderer, so they can't draw.
// A canvas run throws too, so that every renderer behaves alike. The GPU
// renderers' tests skip without Flutter GPU.

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_gpu/gpu.dart' as gpu;
import 'package:flutter_test/flutter_test.dart';
import 'package:rasterizer_gpu/rasterizer_gpu.dart';
import 'package:rasterizer_gpu/src/atlas.dart';
import 'package:rasterizer_gpu/src/canvas_renderer.dart';
import 'package:rasterizer_gpu/src/meshes.dart';

final _svg = Uint8List.fromList(
  utf8.encode(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10">'
    '<rect width="10" height="10" fill="red"/></svg>',
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final backend in RasterizerBackend.values) {
    test('a ${backend.name} run throws when drawn after its renderer is '
        'disposed of', () async {
      final RasterizerRenderer renderer;
      if (backend == RasterizerBackend.canvas) {
        renderer = CanvasRenderer(1);
      } else {
        final support = RasterizerGpu.of(backend).support;
        if (support != RasterizerSupport.supported) {
          markTestSkipped('support ${support.name}');
          return;
        }
        // This package's own tests have its assets without the packages/
        // prefix.
        final library = await gpu.ShaderLibrary.fromAsset(
          RasterizerGpu.shaderBundle.replaceFirst(
            'packages/rasterizer_gpu/',
            '',
          ),
        );
        renderer = backend == RasterizerBackend.mesh
            ? MeshRenderer(library!, 1, 1)
            : AtlasRenderer.debug(library!);
      }
      final scene = RasterizerScene.fromSvg(
        _svg,
        backend: backend,
        maxSize: 100,
      );
      addTearDown(scene.dispose);
      final frame = renderer.beginFrame(100, 80);
      final run = frame.addRun()
        ..add(scene, 1, 0, 0, 1, 0, 0)
        ..place();
      frame.render();
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      run.draw(canvas);
      renderer.dispose();
      expect(
        () => run.draw(canvas),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            'RasterizerRenderer disposed',
          ),
        ),
      );
      recorder.endRecording().dispose();
    });
  }
}
