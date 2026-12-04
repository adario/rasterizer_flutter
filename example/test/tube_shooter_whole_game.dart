// Helpers that the headless and the device tests of a whole Tube Shooter game
// share.
import 'package:flame/components.dart';
import 'package:flame_rasterizer_example/stories/games/tube_shooter/components/climber_component.dart';
import 'package:flame_rasterizer_example/stories/games/tube_shooter/shooter_mode.dart';
import 'package:flame_rasterizer_example/stories/games/tube_shooter/tube_shooter_example.dart';
import 'package:flame_vector_rasterizer/flame_vector_rasterizer.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

/// Watches [game] after each frame for anything that falls back from the
/// [expected] renderer.
///
/// It reports a renderer other than [expected], and any shown path component
/// that has no [VectorRasterizerScene], so it draws with `Canvas.drawPath`, or
/// that has a scene of another renderer. It also stops at the test's end, in
/// case the test fails before it calls [stop].
class FallbackWatch(
  final RasterizerTubeShooterExample game,
  final VectorRasterizerBackend expected,
) {
  this {
    SchedulerBinding.instance.addPostFrameCallback(_check);
    addTearDown(stop);
  }

  /// What fell back, each named once, with the game state it fell back in.
  final problems = <String>{};

  /// The game states of the frames it checked.
  final states = <TubeState>{};

  /// How many frames it checked.
  int frames = 0;

  bool _stopped = false;

  /// Stops watching.
  void stop() => _stopped = true;

  void _check(Duration _) {
    if (_stopped) {
      return;
    }
    SchedulerBinding.instance.addPostFrameCallback(_check);
    final renderer = game.rasterizer;
    // The game draws nothing before its renderer is ready, or once it's gone.
    if (renderer == null) {
      return;
    }
    frames++;
    final state = game.shooter.state;
    states.add(state);
    if (renderer.backend != expected) {
      problems.add('${state.name}: the ${renderer.backend.name} renderer');
    }
    for (final path
        in game.descendants().whereType<RasterizerPathComponent>()) {
      if (!path.isMounted || _isHidden(path)) {
        continue;
      }
      final scene = path.debugScene;
      if (scene == null) {
        problems.add(
          '${state.name}: Canvas.drawPath under ${path.parent.runtimeType}',
        );
      } else if (scene.backend != expected) {
        problems.add(
          '${state.name}: a ${scene.backend.name} scene under '
          '${path.parent.runtimeType}',
        );
      }
    }
  }

  /// Returns whether [component] is under a hidden ancestor, so that it doesn't
  /// draw at all.
  static bool _isHidden(Component component) => component.ancestors().any(
    (ancestor) => ancestor is HasVisibility && !ancestor.isVisible,
  );
}

/// Plays a whole game of [game], tapping at [center] and pumping with
/// [pumpFor].
///
/// With the game's runs off, it goes through every [TubeState] but a run's:
/// the zoom, a level begun by a tap, and play, with a finger that fires while
/// it drags left and right. Then come a purge, a lost ship, a cleared round's
/// drop and the next round. It loses the other lives until Game Over, and
/// starts a new game up to READY.
Future<void> playWholeGame(
  WidgetTester tester,
  TubeShooterExample game,
  Offset center,
  Future<void> Function(double seconds, {bool Function()? done}) pumpFor,
) async {
  Future<void> reach(TubeState state, {double seconds = 15}) async {
    await pumpFor(seconds, done: () => game.shooter.state == state);
    expect(game.shooter.state, state);
  }

  // The game may still be in play, or wait on READY after the zoom or a lost
  // ship. An enemy can destroy the ship at any time.
  Future<void> begin() async {
    await pumpFor(
      15,
      done: () =>
          game.shooter.state == TubeState.ready ||
          game.shooter.state == TubeState.play,
    );
    if (game.shooter.state == TubeState.ready) {
      await tester.tapAt(center);
      await reach(TubeState.play, seconds: 1);
    }
    expect(game.shooter.state, TubeState.play);
  }

  // A climber at the rim in the ship's lane destroys the ship.
  void loseShip() => game.shooter.addEnemy(
    ClimberComponent(lane: game.shooter.player.lane, depth: 0),
  );

  await begin();
  final finger = await tester.startGesture(center);
  for (var i = 0; i < 240 && game.shooter.state == TubeState.play; i++) {
    await finger.moveBy(Offset(i % 60 < 30 ? 8 : -8, 0));
    await pumpFor(1 / 60);
  }
  await finger.up();
  game.shooter.purge();
  await pumpFor(0.5);

  await begin();
  loseShip();
  await reach(TubeState.dying, seconds: 1);

  await begin();
  game.shooter.clearSpawns();
  for (final enemy in [...game.shooter.enemies]) {
    game.shooter.discard(enemy);
  }
  await reach(TubeState.drop, seconds: 1);
  await reach(TubeState.zoom);

  do {
    await begin();
    loseShip();
    await pumpFor(
      5,
      done: () =>
          game.shooter.state == TubeState.ready ||
          game.shooter.state == TubeState.over,
    );
  } while (game.shooter.state != TubeState.over);
  await pumpFor(0.5);
  await tester.tapAt(center);
  await reach(TubeState.zoom, seconds: 2);
  await reach(TubeState.ready);
}
