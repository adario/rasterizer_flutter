import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame_rasterizer_example/commons/example_colors.dart';
import 'package:flame_rasterizer_example/commons/svg_renderers.dart';
import 'package:flame_rasterizer_example/stories/games/svg_shooter/components/explosion_component.dart';
import 'package:flame_rasterizer_example/stories/games/svg_shooter/svg_shooter_example.dart';
import 'package:flame_vector_rasterizer/flame_vector_rasterizer.dart';

/// A kind of enemy: its SVG, whether to turn it by 180° so that it faces
/// down, and whether it swings.
typedef EnemyKind = ({ExampleSvg svg, bool turned, bool swings});

/// What an enemy picks at random: its tint, the angle that it swings by to each
/// side or tilts by, and its velocity.
typedef EnemyPicks = ({
  Color color,
  double swing,
  double tilt,
  Vector2 velocity,
});

/// An enemy of [kind], which falls down the game and explodes when hit.
///
/// It tints its SVG with a random color from [ExampleColors.dynamics], and has
/// a passive [SvgHitbox].
///
/// An enemy that swings falls straight down at [speed], and swings like a
/// pendulum around its center by a random angle. Its swing starts [age] seconds
/// in, as the first wave's enemies have already been falling that long. [age]
/// then grows by the seconds that it falls. Other enemies tilt by a random
/// angle, and fly where they point at a random speed around [speed].
///
/// Given the picks of an enemy in a game with another renderer, it uses those
/// instead of random ones.
class EnemyComponent(
  final EnemyKind kind, {
  required super.position,
  var double age = 0,
  EnemyPicks? from,
}) extends PositionComponent with HasGameRef<SvgShooterExample> {
  /// The enemies' speed, in world units a second: 10% slower than Rogue
  /// Shooter's 150.
  static const speed = 135;

  /// The largest tilt to either side of an enemy that doesn't swing, in whole
  /// degrees.
  static const tiltDegrees = 15;

  /// The largest difference, either way, between a tilted enemy's speed and
  /// [speed], as a fraction of [speed].
  static const speedSpread = 0.1;

  /// The smallest and the largest angle that a swing turns to each side, in
  /// whole degrees.
  static const swingDegrees = (least: 5, most: 15);

  /// The seconds that a full swing takes: from upright to one side, then to the
  /// other side, and back.
  static const swingPeriod = 2.0;

  /// The enemies' size: about 15% larger than Rogue Shooter's enemies, which
  /// are 25 across.
  ///
  /// The SVGs' content fills the full height of their square.
  static final Vector2 initialSize = Vector2.all(29);

  /// The picks to use instead of random ones, if any.
  final EnemyPicks? _from = from;

  /// What it picked when it loaded.
  late final EnemyPicks picks;

  /// The tint of its SVG.
  Color get color => picks.color;

  /// Where it flies, and how fast, in world units a second.
  Vector2 get velocity => picks.velocity;

  this
    : super(
        size: initialSize,
        anchor: Anchor.center,
        angle: kind.turned ? math.pi : 0,
      );

  @override
  Future<void> onLoad() async {
    picks = _from ?? _pick(gameRef.random);
    final svg = kind.svg.component()..size = size;
    (svg as HasPaint).tint(color);
    addAll([
      svg,
      SvgHitbox(
        kind.svg.outline,
        size: size,
        collisionType: CollisionType.passive,
      ),
    ]);
    if (kind.swings) {
      add(
        RotateEffect.by(
          picks.swing,
          InfiniteEffectController(SineEffectController(period: swingPeriod))
            ..advance(age),
        ),
      );
    } else {
      angle += picks.tilt;
    }
  }

  /// Picks its tint, its swing or tilt, and its velocity with [random].
  EnemyPicks _pick(math.Random random) {
    const colors = ExampleColors.dynamics;
    final color = colors[random.nextInt(colors.length)];
    if (kind.swings) {
      final (:least, :most) = swingDegrees;
      final degrees = least + random.nextInt(most - least + 1);
      return (
        color: color,
        swing: degrees * math.pi / 180,
        tilt: 0,
        velocity: Vector2(0, speed.toDouble()),
      );
    }
    final degrees = random.nextInt(2 * tiltDegrees + 1) - tiltDegrees;
    final tilt = degrees * math.pi / 180;
    final spread = speedSpread * (2 * random.nextDouble() - 1);
    return (
      color: color,
      swing: 0,
      tilt: tilt,
      velocity: Vector2(0, speed * (1 + spread))..rotate(tilt),
    );
  }

  @override
  void update(double dt) {
    super.update(dt);
    age += dt;
    position.addScaled(velocity, dt);
    // Remove it when it passes the bottom, or when it's wholly outside a side,
    // where a tilted enemy can fly.
    final reach = size.length / 2;
    if (y >= gameRef.size.y || x < -reach || x > gameRef.size.x + reach) {
      removeFromParent();
    }
  }

  /// Explodes when a missile hits it, and scores a point.
  void takeHit() {
    if (_explode(ExplosionKind.missileHit)) {
      gameRef.increaseScore();
    }
  }

  /// Explodes in red when it hits the player, without scoring.
  ///
  /// Returns whether it exploded: after the first hit, it does nothing.
  bool hitPlayer() => _explode(ExplosionKind.playerHit);

  /// Removes it with an explosion of [kind] and returns true, unless it's
  /// removed already.
  ///
  /// A missile and the player can hit it in the same frame.
  bool _explode(ExplosionKind kind) {
    if (isRemoving || isRemoved) {
      return false;
    }
    removeFromParent();
    gameRef.explosionGroup.add(ExplosionComponent(kind, position: position));
    return true;
  }
}

/// An [SvgHitbox] that collides only with enemies, for the missiles and the
/// player.
///
/// Flame's default broadphase pairs any two hitboxes, either of them active,
/// whose bounds overlap across, and doesn't ask `onComponentTypeCheck`. So a
/// volley's missiles would otherwise test their outlines against each other
/// and against the player.
class EnemyTargetHitbox(super.outline, {super.size}) extends SvgHitbox {
  @override
  bool possiblyIntersects(ShapeHitbox other) =>
      other.hitboxParent is EnemyComponent && super.possiblyIntersects(other);
}
