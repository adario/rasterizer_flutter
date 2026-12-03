import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/extensions.dart';
import 'package:flame_forge2d/flame_forge2d.dart' hide World;
import 'package:flame_rasterizer_example/commons/example_colors.dart';
import 'package:flame_rasterizer_example/commons/forge2d.dart';
import 'package:flame_rasterizer_example/commons/vector_text_component.dart';
import 'package:flame_rasterizer_example/stories/games/revolute_pinball/components/outlined.dart';
import 'package:flame_rasterizer_example/stories/games/revolute_pinball/revolute_pinball_example.dart';

/// An open-top, U-shaped bucket around [inner], which takes a bright color
/// while it's [full].
///
/// It collides as its outline's convex pieces. When a body has stayed in it for
/// [_countTime], the bucket's body count fades in above it for a while. When
/// all its bodies are at rest, how close they are to filling it fades in below
/// it, as a percentage. A body scores only once. When another bucket starts
/// emptying, this one [kick]s its bodies up and out.
class BucketComponent(final Rect inner)
    extends BodyComponent
    with GlowingBody, Outlined {
  this : super(paint: Paint()..color = ExampleColors.slate);

  /// It's full when it holds at least [_fullCount] bodies, all at rest, whose
  /// total area is at least [_fullShare] of its own.
  static const _fullCount = 2;
  static const _fullShare = 0.4;

  /// How long a body must stay in it to count, in seconds.
  static const _countTime = 1.0;

  /// The score for each square meter of a body that comes to rest in it,
  /// multiplied by the share of the bucket that its bodies fill.
  static const _scorePerArea = 400;

  /// How many times its bodies' area it gives back to the energy when full.
  static const _refund = 2.0;

  static const _countCap = 2.4;

  /// A kick throws its bodies up [_kickHeight] times its inner height, with a
  /// sideways speed of up to [_kickSpread] times the upward one, and a spin of
  /// up to [_kickSpin] radians a second.
  static const _kickHeight = 3.0;
  static const _kickSpread = 0.15;
  static const _kickSpin = 2.0;

  /// A kick jolts its drawing up by [_jolt] times its inner height, taking
  /// [_joltUp] seconds to go up and [_joltBack] seconds to come back.
  static const _jolt = 0.08;
  static const _joltUp = 0.05;
  static const _joltBack = 0.15;

  /// Its walls' thickness, outside [inner].
  static const thickness = 0.6;

  /// How many segments make each of the bottom's half ellipses.
  static const _segments = 48;

  /// The radii and the center of the bottom's inner half ellipse, which is as
  /// wide as [inner] and at most as deep.
  late final _rx = inner.width / 2;
  late final _ry = math.min(_rx, inner.height);
  late final _center = Offset(inner.center.dx, inner.bottom - _ry);

  /// Whether [point] is inside the bucket.
  bool holds(Offset point) {
    final d = point - _center;
    return inner.contains(point) &&
        (d.dy <= 0 || math.pow(d.dx / _rx, 2) + math.pow(d.dy / _ry, 2) <= 1);
  }

  /// Straight sides down to the bottom's half ellipse.
  @override
  late final outline = () {
    const w = thickness;
    List<Vector2> arc(double rx, double ry, {required bool leftToRight}) =>
        List.generate(_segments + 1, (i) {
          final a = (leftToRight ? _segments - i : i) * math.pi / _segments;
          return Vector2(
            _center.dx + rx * math.cos(a),
            _center.dy + ry * math.sin(a),
          );
        });
    return [
      Vector2(inner.left - w, inner.top),
      Vector2(inner.left, inner.top),
      ...arc(_rx, _ry, leftToRight: true),
      Vector2(inner.right, inner.top),
      Vector2(inner.right + w, inner.top),
      ...arc(_rx + w, _ry + w, leftToRight: false),
    ];
  }();

  /// Its bodies, with how long each has been in it and how long it has been
  /// still.
  var _inside = <BodyComponent, double>{};
  var _still = <BodyComponent, double>{};

  /// The maps that [track] fills next, and swaps with [_inside] and [_still],
  /// so that it makes no new maps.
  var _nextInside = <BodyComponent, double>{};
  var _nextStill = <BodyComponent, double>{};

  /// How many bodies counted at the last [track], or null before the first.
  int? _count;

  /// The bodies that count and haven't scored yet.
  final _arrivals = <BodyComponent>{};

  /// Whether it's full, and so emptying.
  bool get full => _emptying.isNotEmpty;

  /// Whether [body] is one of the bodies it's emptying.
  bool empties(BodyComponent body) => _emptying.containsKey(body);

  RevolutePinballExample get _game => findGame()! as RevolutePinballExample;

  /// How long emptying takes in all, and how long each body takes to shrink, in
  /// seconds.
  static const _emptyTime = 5.0;
  static const _shrinkTime = 2.0;

  /// The bodies being emptied, which shrink from the bottom up, and the time
  /// since emptying started.
  final _emptying = <BodyComponent, _Shrink>{};
  double _emptyClock = 0;

  bool _atRest(BodyComponent b) =>
      _still[b]! >= RevolutePinballExample.restTime;

  /// Whether [body] has stayed in it for [_countTime].
  bool counts(BodyComponent body) => (_inside[body] ?? 0) >= _countTime;

  /// How close its bodies were to filling it when its percentage last showed,
  /// up to 1, or 0 after it has emptied.
  ///
  /// Bodies carried over from a game with another renderer set it without
  /// showing the percentage. So do the bodies left after a [kick], when they
  /// come to rest.
  double get level => _level ?? 0;
  double? _level;

  /// Sets [level] back to 0, for a new game.
  void restart() => _level = 0;

  /// Whether [level] still includes the bodies it's emptying.
  var _stale = false;

  /// Goes on from where [other], if given, left off, for a rebuilt table
  /// whose bodies moved from [other] into it: with its bodies, its level,
  /// and the bodies it was emptying, which shrink on and go.
  void takeOver(BucketComponent? other) {
    if (other == null) {
      return;
    }
    _inside = {...other._inside};
    _still = {...other._still};
    _arrivals.addAll(other._arrivals);
    _emptying.addAll(other._emptying);
    _emptyClock = other._emptyClock;
    _level = other._level;
    _stale = other._stale;
  }

  /// The texts above and below it.
  final _texts = <bool, VectorTextComponent>{};

  /// Its inner area: a rectangle above a half ellipse.
  late final _area =
      inner.width * (inner.height - _ry) + math.pi * _rx * _ry / 2;

  /// The area of [bodies], as a share of its own.
  double _shareOf(Iterable<BodyComponent> bodies) =>
      bodies.fold(0.0, (sum, b) => sum + RevolutePinballExample.area(b)) /
      _area;

  double get _share => _shareOf(_inside.keys);

  /// How close [share] is to filling it, up to 1.
  static double _levelOf(double share) => math.min(1, share / _fullShare);

  static double _bottom(BodyComponent b) =>
      b.body.shapes.map((s) => s.aabb.upperBound.y).reduce(math.max);

  /// Updates its bodies from [bodies], after [dt] more seconds.
  ///
  /// When they're all at rest, it scores those that came in, and starts
  /// emptying if it's full.
  void track(Iterable<BodyComponent> bodies, double dt) {
    _empty(dt);
    final inside = _nextInside..clear();
    final still = _nextStill..clear();
    for (final b in bodies) {
      if (!b.isLoaded ||
          _emptying.containsKey(b) ||
          !holds(b.body.position.toOffset())) {
        continue;
      }
      if (_game.settled.remove(b)) {
        inside[b] = _countTime;
        still[b] = RevolutePinballExample.restTime;
        continue;
      }
      final time = inside[b] = (_inside[b] ?? 0) + dt;
      still[b] = RevolutePinballExample.isStill(b.body)
          ? (_still[b] ?? 0) + dt
          : 0;
      if (time >= _countTime && time - dt < _countTime) {
        _arrivals.add(b);
      }
    }
    _nextInside = _inside;
    _nextStill = _still;
    _inside = inside;
    _still = still;
    _arrivals.removeWhere((b) => !inside.containsKey(b));
    final count = inside.keys.where(counts).length;
    if (_count case final last? when count > last) {
      _show('$count', below: false);
    }
    _count = count;
    if (inside.isEmpty || !inside.keys.every((b) => counts(b) && _atRest(b))) {
      return;
    }
    final share = _share;
    if (_arrivals.isNotEmpty || _level == null) {
      _level = _levelOf(share);
      _stale = false;
    }
    if (_arrivals.isNotEmpty) {
      final game = _game;
      var scored = false;
      for (final b in _arrivals) {
        if (game.scored.add(b)) {
          game.score += (_scorePerArea * RevolutePinballExample.area(b) * share)
              .round();
          scored = true;
        }
      }
      _arrivals.clear();
      if (scored) {
        game.play(PinballSound.score);
      }
      _show('${(100 * _levelOf(share)).round()}%', below: true);
    }
    if (!full && inside.length >= _fullCount && share >= _fullShare) {
      _startEmptying(inside.keys.toList());
    }
  }

  /// Kicks its bodies up and out, as if hit at its bottom, and jolts its
  /// drawing.
  void kick() {
    final game = _game;
    final random = game.random;
    final speed = math.sqrt(
      2 * game.world.gravity.y * _kickHeight * inner.height,
    );
    for (final b in _inside.keys) {
      final spread = (2 * random.nextDouble() - 1) * _kickSpread * speed;
      b.body
        ..applyLinearImpulse(Vector2(spread, -speed) * b.body.mass)
        ..angularVelocity += (2 * random.nextDouble() - 1) * _kickSpin;
    }
    // Unless it's emptying, the bodies left in it set its level when they come
    // to rest.
    if (!full) {
      _level = null;
    }
    glow?.add(
      MoveByEffect(
        Vector2(0, -_jolt * inner.height),
        EffectController(duration: _joltUp, reverseDuration: _joltBack),
      ),
    );
  }

  /// Subtracts [_refund] times the area of [bodies] from the drained area,
  /// kicks the other buckets, and shrinks the bodies from the bottom up.
  void _startEmptying(List<BodyComponent> bodies) {
    final game = _game
      ..play(PinballSound.empty)
      ..kickBuckets(except: this);
    game.drainedArea = math.max(
      0,
      game.drainedArea -
          _refund *
              bodies.fold(
                0.0,
                (sum, b) => sum + RevolutePinballExample.area(b),
              ),
    );
    bodies.sort((a, b) => _bottom(b).compareTo(_bottom(a)));
    final step = bodies.length < 2
        ? 0.0
        : (_emptyTime - _shrinkTime) / (bodies.length - 1);
    for (final (i, b) in bodies.indexed) {
      _emptying[b] = _Shrink(b, i * step);
    }
    _emptyClock = 0;
    _stale = true;
    _inside = {};
    _still = {};
    _count = 0;
    _arrivals.clear();
  }

  /// Continues emptying by [dt] seconds without tracking the bodies, for a game
  /// that's over.
  void finishEmptying(double dt) => _empty(dt);

  /// Shrinks the emptying bodies by [dt] more seconds, and removes them when
  /// emptying is done.
  void _empty(double dt) {
    _emptying.removeWhere((b, _) => b.isRemoving || b.isRemoved);
    if (_emptying.isEmpty) {
      return;
    }
    _emptyClock += dt;
    for (final shrink in _emptying.values) {
      shrink.update((_emptyClock - shrink.start) / _shrinkTime);
    }
    if (_emptyClock >= _emptyTime) {
      _game.removeBodies(_emptying.keys.toList());
      _emptying.clear();
      if (_stale) {
        _level = 0;
      }
    }
  }

  @override
  void update(double dt) {
    paint.color = full ? ExampleColors.dynamicColor(4) : ExampleColors.slate;
    super.update(dt);
  }

  /// Fades in [text] for a while, below the bucket if [below], or above it.
  void _show(String text, {required bool below}) {
    _texts[below]?.removeFromParent();
    add(
      _texts[below] =
          VectorTextComponent(
              text: text,
              capHeight: _countCap,
            )
            ..position = Vector2(
              inner.center.dx,
              below
                  ? inner.bottom + thickness + 0.5 + _countCap / 2
                  : inner.top - 0.5 - _countCap / 2,
            )
            ..opacity = 0
            ..add(
              SequenceEffect([
                OpacityEffect.fadeIn(EffectController(duration: 0.3)),
                OpacityEffect.fadeOut(
                  EffectController(duration: 0.5, startDelay: 2),
                ),
                RemoveEffect(),
              ]),
            ),
    );
  }

  @override
  Body createBody() {
    final body = world.createBody(BodyDef());
    addPieces(
      body,
      ShapeDef(
        material: SurfaceMaterial(friction: 0.5),
        enableHitEvents: true,
      ),
    );
    return body;
  }
}

/// Shrinks [_body]'s shapes and drawing as a bucket empties it, starting
/// [start] seconds after the emptying starts.
class _Shrink(final BodyComponent _body, final double start) {
  static const _smallest = 0.2;

  /// Its shapes and drawing at full size, saved before the first shrink.
  late final _shapes = [
    for (final shape in _body.body.shapes)
      (
        geometry: shape.geometry,
        def: ShapeDef(
          density: shape.density,
          material: SurfaceMaterial(
            friction: shape.friction,
            restitution: shape.restitution,
          ),
          filter: shape.filter,
          enableContactEvents: shape.contactEventsEnabled,
        ),
      ),
  ];
  late final _children = [
    for (final c in _body.children.whereType<PositionComponent>())
      (component: c, position: c.position.clone(), scale: c.scale.clone()),
  ];

  var _scale = 1.0;

  /// Scales it for [progress] from 0 to 1, by recreating its shapes.
  void update(double progress) {
    final scale = 1 + (_smallest - 1) * progress.clamp(0, 1);
    if (scale == _scale) {
      return;
    }
    final shapes = _shapes;
    _scale = scale;
    final body = _body.body;
    for (final shape in body.shapes) {
      shape.destroy();
    }
    for (final (:geometry, :def) in shapes) {
      final scaled = switch (geometry) {
        Circle(:final center, :final radius) => Circle(
          center: center * scale,
          radius: radius * scale,
        ),
        Polygon(:final points?, :final radius) => Polygon([
          for (final p in points) p * scale,
        ], radius: radius * scale),
        _ => geometry,
      };
      try {
        body.createShape(scaled, def);
      } on ArgumentError {
        // Too small for a hull: the shape is dropped.
      }
    }
    for (final (:component, :position, :scale) in _children) {
      component
        ..position = position * _scale
        ..scale = scale * _scale;
    }
  }
}
