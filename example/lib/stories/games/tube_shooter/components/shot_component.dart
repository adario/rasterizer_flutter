import 'dart:math' as math;

import 'package:flame_rasterizer_example/stories/games/tube_shooter/components/lane_component.dart';
import 'package:flame_rasterizer_example/stories/games/tube_shooter/shapes.dart';
import 'package:flame_rasterizer_example/stories/games/tube_shooter/tube.dart';

/// A shot from the ship, which flies down its lane and disappears at the far
/// end.
///
/// It stops at the far end for its next move, as the game meets it with what
/// it passed only after the move.
class ShotComponent({
  required super.lane,
  required super.depth,
  super.previousDepth,
}) extends LaneComponent {
  this : super(Shapes.shot, TubeColors.shot);

  /// The seconds a shot takes to cross the tube.
  static const crossTime = 0.5;

  @override
  void move(double dt) {
    if (depth >= Tube.depth) {
      shooter.discard(this);
      return;
    }
    depth = math.min(depth + dt * Tube.depth / crossTime, Tube.depth);
  }
}

/// A shot from an enemy, which flies up its lane in the level's
/// `enemyShotTime`.
///
/// The game removes it at the rim, where it destroys the ship if the ship is
/// in its lane.
class EnemyShotComponent({
  required super.lane,
  required super.depth,
  super.previousDepth,
}) extends LaneComponent {
  this : super(Shapes.enemyShot, TubeColors.shot);

  @override
  void move(double dt) {
    final speed = shooter.pace * Tube.depth / shooter.level.enemyShotTime;
    depth -= dt * speed;
  }
}
