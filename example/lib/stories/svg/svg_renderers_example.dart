import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame_rasterizer_example/commons/example_game.dart';
import 'package:flame_rasterizer_example/commons/svg_renderers.dart';
import 'package:flame_vector_rasterizer/flame_vector_rasterizer.dart';
import 'package:flutter/widgets.dart';

export '../../commons/svg_renderers.dart'
    show SvgCacheMode, SvgCacheSize, SvgRenderer, svgNames;

/// The values of the example's knobs, except Zoom and Speed.
typedef SvgRenderersSettings = ({
  SvgRenderer renderer,
  String svg,
  int count,
  bool fade,
  SvgCacheMode cacheMode,
  SvgCacheSize cacheSize,
});

/// The state that a game with another renderer resumes from: the world's time,
/// which the rotations follow.
typedef SvgRenderersSnapshot = ({double time});

/// The same SVG drawn many times: see [description].
///
/// A master SVG rotates at the world's origin, which the camera looks at, and a
/// ring of more SVGs rotates around it, as many as [settings] say. Each SVG in
/// the ring is smaller and starts later than the one before. Subclasses pick
/// what loads and draws the SVG: see [ExampleSvgs].
///
/// Given the [snapshot] of a game with another renderer, the game resumes from
/// it, so the SVGs keep turning from the same angles.
abstract class SvgRenderersExample(
  var SvgRenderersSettings _settings, {
  required super.status,
  SvgRenderersSnapshot? from,
}) extends ExampleGame with ExampleSvgs {
  /// Creates the game for the renderer in [settings], resuming from [from] if
  /// given.
  factory SvgRenderersExample.of(
    SvgRenderersSettings settings,
    ValueNotifier<String> status, {
    SvgRenderersSnapshot? from,
  }) => settings.renderer == SvgRenderer.flameSvg
      ? FlameSvgRenderersExample(settings, status: status, from: from)
      : RasterizerRenderersExample(settings, status: status, from: from);

  static const description = '''
    The same SVG drawn many times, by flame_vector_rasterizer or by flame_svg: one in
    the centre, and a ring of 10 to 500 around it, all rotating.

    GPU (mesh), GPU (atlas) and Canvas draw with flame_vector_rasterizer, through one
    of vector_rasterizer's renderers. The mesh renderer, the default, imports
    each SVG once into triangles that stay on the GPU. The atlas renderer
    rasterizes the SVGs into an atlas each frame. The canvas renderer draws
    their paths into Flutter's canvas. A GPU entry is inactive where its
    renderer can't run, as on the web. Flame SVG draws with flame_svg, which
    caches each SVG as an image per size on screen. Zoomed in,
    flame_vector_rasterizer stays sharp, while flame_svg makes new images or scales
    the ones it cached, as the cache knobs say.

    The other knobs pick the SVG and the SVG number, fade the ring's SVGs,
    zoom the camera and change the rotation's speed. Only a new renderer makes
    a new game, which turns on from the same angles. The bar under the game
    shows the renderer, the frame times and the renderer's own numbers.

    flame_vector_rasterizer doesn't support clip paths, so alien, invader_1,
    invader_2, recycle, recycle_merge, setup and setup_merge draw unclipped
    with it.
  ''';

  static const _turn = 2 * math.pi;

  /// Seconds per turn.
  static const _turnTime = 2.0;

  /// The settings that the components were built for, or null before the first
  /// build.
  SvgRenderersSettings? _built;

  /// The SVG that the components draw, or null if it failed to load.
  ExampleSvg? _svg;

  /// What [_svg] was loaded for: its name and flame_svg's cache settings.
  ({String svg, SvgCacheMode cacheMode, SvgCacheSize cacheSize})? _svgKey;

  /// Old SVGs to free after the components that drew them are removed.
  final _retired = <ExampleSvg>[];

  /// The SVG in the centre.
  PositionComponent? _master;
  final _ring = <PositionComponent>[];

  /// Seconds of the world's time, scaled by [speed], since the story's first
  /// game started.
  ///
  /// The rotations follow it, so that new components start at the same angles
  /// as the ones they replace.
  double _time = from?.time ?? 0;

  /// Whether [onLoad] has run.
  bool _started = false;

  /// Whether [_apply] is running. A second call then returns at once and leaves
  /// the work to the running one.
  bool _applying = false;

  /// The values of the knobs.
  ///
  /// New values change the running game, except for the renderer: a game always
  /// draws with the renderer it was made for.
  ///
  /// Any change replaces the components with new ones at the same angles. A new
  /// SVG or flame_svg cache setting reloads the SVG first.
  SvgRenderersSettings get settings => _settings;
  set settings(SvgRenderersSettings value) {
    assert(value.renderer == _settings.renderer, 'A game has one renderer');
    if (value == _settings) {
      return;
    }
    _settings = value;
    if (_started) {
      _apply();
    }
  }

  /// The state that a game with another renderer resumes from.
  SvgRenderersSnapshot get snapshot => (time: _time);

  /// Whether the components match the settings. They don't while a new SVG
  /// loads.
  @visibleForTesting
  bool get settled => _built == _settings;

  @override
  Future<void> onLoad() async {
    _started = true;
    await _apply();
  }

  /// Builds the components for the settings, loading the SVG first if it
  /// changed.
  ///
  /// It loops until the components match the settings, as the settings can
  /// change while an SVG loads.
  Future<void> _apply() async {
    if (_applying) {
      return;
    }
    _applying = true;
    try {
      while (!isRemoved && _built != _settings) {
        final target = _settings;
        final key = (
          svg: target.svg,
          cacheMode: target.cacheMode,
          cacheSize: target.cacheSize,
        );
        if (key != _svgKey) {
          ExampleSvg? svg;
          String? error;
          try {
            svg = await loadSvg('assets/svgs/${target.svg}.svg');
          } on Object catch (e) {
            // For example tiger.svg, which the pub.dev package leaves out: see
            // assets/.pubignore.
            error = "Couldn't load ${target.svg}.svg: $e";
          }
          final settled =
              (
                svg: _settings.svg,
                cacheMode: _settings.cacheMode,
                cacheSize: _settings.cacheSize,
              ) ==
              key;
          if (isRemoved || !settled) {
            // The game was removed, or the knobs picked another SVG, while
            // this one loaded.
            if (svg != null) {
              unloadSvg(svg);
            }
            continue;
          }
          if (_svg case final old?) {
            _retired.add(old);
          }
          _svg = svg;
          _svgKey = key;
          if (error != null) {
            status.value = error;
          }
        }
        _build();
      }
    } finally {
      _applying = false;
    }
  }

  /// Replaces the components with new ones for the settings, at the same angles
  /// as the ones they replace.
  ///
  /// Without an SVG, it adds no components, and the status keeps showing the
  /// error.
  void _build() {
    final settings = _settings;
    world.removeAll([?_master, ..._ring]);
    _master = null;
    _ring.clear();
    _built = settings;
    final svg = _svg;
    if (svg == null) {
      stopStatus();
      return;
    }
    final (:angle, :rotation) = _rotation();
    final master = svg.component(priority: 1)
      ..anchor = Anchor.center
      ..angle = angle
      ..add(rotation);
    _master = master;
    world.add(master);
    // As in flame_extended_svg, each ring SVG is smaller and starts later than
    // the one before. With Fade SVGs on, it's also fainter. All draw above the
    // master.
    final count = settings.count;
    for (var i = 0; i < count; i++) {
      final f = i / count;
      final (:angle, :rotation) = _rotation(delay: _turnTime * 0.5 * f);
      final component =
          svg.component(
              priority: count + 1 - i,
              paint: settings.fade && i > 0 ? fadePaint(1 - 0.75 * f) : null,
            )
            ..anchor = Anchor.center
            ..scale = Vector2.all(1 - 0.75 * f)
            ..angle = _turn * (i + 1) / count + math.pi / 2 + angle
            ..add(rotation);
      _ring.add(component);
    }
    world.addAll(_ring);
    _layout();
    startStatus();
  }

  /// Returns the angle and the rotation effect of an SVG that turns once every
  /// [_turnTime], starting [delay] after the game did.
  ///
  /// The angle is how far it has turned at the world's [_time]. The effect
  /// keeps it turning from there.
  ({double angle, Effect rotation}) _rotation({double delay = 0}) => (
    angle: _turn * (math.max(0.0, _time - delay) / _turnTime % 1),
    rotation: RotateEffect.by(
      _turn,
      EffectController(
        duration: _turnTime,
        startDelay: math.max(0.0, delay - _time),
        infinite: true,
      ),
    ),
  );

  @override
  void update(double dt) {
    // The world removes the old components and adds the new ones here, before
    // the old SVGs are freed below.
    super.update(dt);
    _time += dt * speed;
    for (final svg in _retired) {
      unloadSvg(svg);
    }
    _retired.clear();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (_master != null) {
      _layout();
    }
  }

  /// Sizes the SVGs to fit a quarter of the game's width and height, keeping
  /// the SVG's aspect ratio.
  ///
  /// It places the master at the world's origin, which the camera looks at,
  /// and the ring around it.
  void _layout() {
    final svg = _svg!;
    final center = size / 2;
    final fit = math.min(
      center.x * 0.5 / svg.size.x,
      center.y * 0.5 / svg.size.y,
    );
    final componentSize = svg.size * fit;
    _master!
      ..position = Vector2.zero()
      ..size = componentSize;
    final radius = (center.x + center.y) * 0.25;
    for (var i = 0; i < _ring.length; i++) {
      final angle = _turn * (i + 1) / _ring.length;
      _ring[i]
        ..position = Vector2(math.cos(angle), math.sin(angle)) * radius
        ..size = componentSize;
    }
  }
}

/// The example with flame_vector_rasterizer: [RasterizerSvgComponent]s draw its
/// SVG, with the renderer that the Renderer knob picks.
class RasterizerRenderersExample(
  super._settings, {
  required super.status,
  super.from,
}) extends SvgRenderersExample
    with HasRasterizer, ExampleRasterizer, RasterizerSvgs {
  this {
    VectorRasterizer.forceCanvas = forceCanvas;
  }

  @override
  SvgRenderer get renderer => settings.renderer;
}

/// The example with flame_svg: its `SvgComponent`s draw its SVG as images,
/// cached as its settings say when the SVG loads.
class FlameSvgRenderersExample(
  super._settings, {
  required super.status,
  super.from,
}) extends SvgRenderersExample with FlameSvgs {
  @override
  SvgCacheMode get cacheMode => settings.cacheMode;

  @override
  SvgCacheSize get cacheSize => settings.cacheSize;
}
