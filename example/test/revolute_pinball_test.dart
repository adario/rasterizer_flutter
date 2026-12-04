import 'dart:math' as math;

import 'package:flame/components.dart' show Component, Vector2;
import 'package:flame/extensions.dart';
import 'package:flame_rasterizer_example/commons/example_colors.dart';
import 'package:flame_rasterizer_example/commons/forge2d.dart';
import 'package:flame_rasterizer_example/commons/game_story.dart';
import 'package:flame_rasterizer_example/commons/material.dart';
import 'package:flame_rasterizer_example/commons/svg_renderers.dart';
import 'package:flame_rasterizer_example/commons/vector_text_component.dart';
import 'package:flame_rasterizer_example/stories/games/revolute_pinball/components/bucket_component.dart';
import 'package:flame_rasterizer_example/stories/games/revolute_pinball/components/flipper_component.dart';
import 'package:flame_rasterizer_example/stories/games/revolute_pinball/components/trail_component.dart';
import 'package:flame_rasterizer_example/stories/games/revolute_pinball/revolute_pinball_example.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'pump_while_loading.dart';

/// Pumps the game with [renderer], and waits for it to load.
Future<RevolutePinballExample> pumpGame(
  WidgetTester tester, {
  SvgRenderer renderer = SvgRenderer.rasterizer,
}) async {
  late RevolutePinballExample game;
  await tester.pumpWidget(
    MaterialApp(
      home: GameStory<RevolutePinballExample, Never>(
        renderer: renderer,
        create: (status, _) => game = RevolutePinballExample.of(
          renderer,
          status,
          pieces: false,
        ),
      ),
    ),
  );
  // The game's assets and Box2D load outside the test's fake time.
  await pumpWhileLoading(tester, () => !game.isLoaded);
  expect(game.isLoaded, isTrue);
  await pumpFrames(tester, 10);
  return game;
}

Future<void> pumpFrames(WidgetTester tester, int frames) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Presses and releases [key].
Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(key);
  await tester.sendKeyUpEvent(key);
}

/// The texts in the game's viewport: READY or GAME OVER, and the HUD.
Iterable<String> textsOf(RevolutePinballExample game) => game
    .camera
    .viewport
    .children
    .whereType<VectorTextComponent>()
    .map((text) => text.text);

List<T> partsOf<T extends Component>(RevolutePinballExample game) =>
    game.world.descendants().whereType<T>().toList();

int bodiesOf(RevolutePinballExample game) =>
    game.svgBodies.length + game.balls.length;

void main() {
  // Tests run without Impeller, so flame_vector_rasterizer draws with
  // vector_rasterizer's canvas renderer. flame_svg shares its loads between
  // tests, so only the first test runs with it.
  for (final renderer in [
    SvgRenderer.flameSvg,
    SvgRenderer.rasterizer,
    SvgRenderer.rasterizerAtlas,
    SvgRenderer.rasterizerCanvas,
  ]) {
    testWidgets('the table loads with ${renderer.label}, at READY', (
      tester,
    ) async {
      final game = await pumpGame(tester, renderer: renderer);
      expect(
        textsOf(game),
        containsAll(['READY', 'ENERGY 100%', 'TARGET 0%', 'DROP 0', 'SCORE 0']),
      );
      expect(partsOf<FlipperComponent>(game), hasLength(2));
      expect(partsOf<BucketComponent>(game), hasLength(2));
      expect(partsOf<CircleShuffler>(game), hasLength(1));
      expect(bodiesOf(game), 0);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('a key starts the game, and drops 12 bodies, but not a '
      "modifier, which goes on to the app, as do the key's release", (
    tester,
  ) async {
    final game = await pumpGame(tester);
    expect(
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft),
      isFalse,
    );
    expect(
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft),
      isFalse,
    );
    await pumpFrames(tester, 2);
    expect(textsOf(game), contains('READY'));
    expect(await tester.sendKeyDownEvent(LogicalKeyboardKey.space), isTrue);
    expect(await tester.sendKeyUpEvent(LogicalKeyboardKey.space), isFalse);
    await pumpFrames(tester, 30);
    expect(textsOf(game), isNot(contains('READY')));
    expect(textsOf(game), contains('DROP 1'));
    expect(bodiesOf(game), 12);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a body hitting the wheel trails', (tester) async {
    final game = await pumpGame(tester);
    await press(tester, LogicalKeyboardKey.space);
    for (var i = 0; i < 300 && partsOf<TrailComponent>(game).isEmpty; i++) {
      await pumpFrames(tester, 1);
    }
    expect(partsOf<TrailComponent>(game), isNotEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a key kicks its flipper, which falls back once released', (
    tester,
  ) async {
    final game = await pumpGame(tester);
    await press(tester, LogicalKeyboardKey.space);
    final [left, right] = partsOf<FlipperComponent>(game);
    final rest = left.body.angle;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
    await pumpFrames(tester, 2);
    expect(left.kicking, isTrue);
    expect(right.kicking, isFalse);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
    await pumpFrames(tester, 60);
    expect(left.kicking, isFalse);
    expect(left.body.angle, closeTo(rest, 0.1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a rebuilt table moves the bodies to the same place on it, so '
      'that none drains, and keeps the energy left', (tester) async {
    tester.view
      ..physicalSize = const Size(1200, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = await pumpGame(tester);
    await press(tester, LogicalKeyboardKey.space);
    await pumpFrames(tester, 2);
    final bodies = bodiesOf(game);
    game.drainedArea = 100;
    await pumpFrames(tester, 1);
    String energy() => textsOf(game).singleWhere((t) => t.startsWith('ENERGY'));
    final left = energy();
    expect(left, isNot('ENERGY 100%'));
    BucketComponent right() =>
        partsOf<BucketComponent>(game).singleWhere((b) => b.inner.left > 0);
    final ball = game.balls.first;
    ball.body
      ..setTransform(right().inner.center.toVector2(), ball.body.rotation)
      ..linearVelocity = Vector2.zero();
    // Narrower than the widest table, so that the right bucket moves in.
    tester.view.physicalSize = const Size(700, 800);
    await pumpFrames(tester, 10);
    expect(right().holds(ball.body.position.toOffset()), isTrue);
    await pumpFrames(tester, 50);
    expect(bodiesOf(game), bodies);
    expect(energy(), left);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a flipper held while the table is rebuilt stays up, and falls '
      'back once released', (tester) async {
    tester.view
      ..physicalSize = const Size(1200, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = await pumpGame(tester);
    await press(tester, LogicalKeyboardKey.space);
    final rest = partsOf<FlipperComponent>(game).first.body.angle;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
    await pumpFrames(tester, 20);
    final up = partsOf<FlipperComponent>(game).first.body.angle;
    expect(up, isNot(closeTo(rest, 0.1)));
    tester.view.physicalSize = const Size(700, 800);
    await pumpFrames(tester, 30);
    final [left, right] = partsOf<FlipperComponent>(game);
    expect(left.body.angle, closeTo(up, 0.1));
    expect(right.body.angle, closeTo(-rest, 0.1));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
    await pumpFrames(tester, 60);
    expect(left.body.angle, closeTo(rest, 0.1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("each Shift key kicks its side's flipper", (tester) async {
    final game = await pumpGame(tester);
    await press(tester, LogicalKeyboardKey.space);
    final [left, right] = partsOf<FlipperComponent>(game);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftRight);
    await pumpFrames(tester, 2);
    expect(left.kicking, isFalse);
    expect(right.kicking, isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftRight);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await pumpFrames(tester, 2);
    expect(left.kicking, isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a body counts in a bucket after 1 s in it, and then scores', (
    tester,
  ) async {
    final game = await pumpGame(tester);
    final bucket = partsOf<BucketComponent>(game).first;
    Ball ball() => Ball(
      bucket.inner.center.toVector2(),
      Vector2.zero(),
      radius: 1,
      color: ExampleColors.slate,
    );
    Iterable<String> texts() =>
        bucket.children.whereType<VectorTextComponent>().map((t) => t.text);

    // One that leaves before 1 s never counts, nor scores.
    final passing = ball();
    game.addBody(passing);
    await pumpFrames(tester, 30);
    expect(bucket.counts(passing), isFalse);
    passing.body.setTransform(Vector2.zero(), passing.body.rotation);
    await pumpFrames(tester, 60);
    expect(bucket.counts(passing), isFalse);
    expect(texts(), isEmpty);

    final staying = ball();
    game.addBody(staying);
    await pumpFrames(tester, 70);
    expect(bucket.counts(staying), isTrue);
    expect(texts(), contains('1'));
    expect(game.score, 0);
    // It rocks in the bucket's bottom for a while.
    for (var i = 0; i < 600 && game.score == 0; i++) {
      await pumpFrames(tester, 1);
    }
    await pumpFrames(tester, 2);
    expect(game.score, greaterThan(0));
    expect(texts().where((t) => t.endsWith('%')), hasLength(1));

    // Once out and back in, it doesn't score again.
    final score = game.score;
    staying.body
      ..setTransform(Vector2.zero(), staying.body.rotation)
      ..linearVelocity = Vector2.zero();
    await pumpFrames(tester, 10);
    staying.body
      ..setTransform(bucket.inner.center.toVector2(), staying.body.rotation)
      ..linearVelocity = Vector2.zero();
    await pumpFrames(tester, 300);
    expect(bucket.counts(staying), isTrue);
    expect(game.score, score);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a bucket emptying kicks the other's bodies up and out", (
    tester,
  ) async {
    // Wide enough for the two balls that fill a bucket to sit side by side.
    tester.view
      ..physicalSize = const Size(1000, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = await pumpGame(tester);
    final [left, right] = partsOf<BucketComponent>(game);
    Ball ball(Vector2 position, double radius) => Ball(
      position,
      Vector2.zero(),
      radius: radius,
      color: ExampleColors.slate,
    );
    final kicked = ball(right.inner.center.toVector2(), 1);
    game.addBody(kicked);
    await pumpFrames(tester, 70);
    expect(right.counts(kicked), isTrue);

    // Two balls of a quarter of the left bucket's area each fill it.
    final inner = left.inner;
    final rx = inner.width / 2;
    final ry = math.min(rx, inner.height);
    final area = inner.width * (inner.height - ry) + math.pi * rx * ry / 2;
    final radius = math.sqrt(area / 4 / math.pi);
    for (final side in [-1, 1]) {
      game.addBody(
        ball(
          inner.center.toVector2() + Vector2(side * 1.1 * radius, 0),
          radius,
        ),
      );
    }
    for (var i = 0; i < 600 && !left.full; i++) {
      await pumpFrames(tester, 1);
    }
    expect(left.full, isTrue);
    expect(kicked.body.linearVelocity.y, lessThan(0));
    var out = false;
    for (var i = 0; i < 60 && !out; i++) {
      await pumpFrames(tester, 1);
      out = kicked.body.position.y < right.inner.top;
    }
    expect(out, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a rebuilt table's bucket goes on counting the bodies that "
      'counted in the one it replaces', (tester) async {
    tester.view
      ..physicalSize = const Size(1000, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = await pumpGame(tester);
    final right = partsOf<BucketComponent>(game).last;
    final ball = Ball(
      right.inner.center.toVector2(),
      Vector2.zero(),
      radius: 1,
      color: ExampleColors.slate,
    );
    game.addBody(ball);
    await pumpFrames(tester, 70);
    expect(right.counts(ball), isTrue);
    // It rocks in the bucket's bottom for a while before it scores.
    expect(game.score, 0);
    tester.view.physicalSize = const Size(1100, 660);
    await pumpFrames(tester, 10);
    final rebuilt = partsOf<BucketComponent>(game).last;
    expect(rebuilt, isNot(same(right)));
    // Sooner than a body counts once it comes in.
    expect(rebuilt.counts(ball), isTrue);
    expect(game.score, 0);
    for (var i = 0; i < 600 && game.score == 0; i++) {
      await pumpFrames(tester, 1);
    }
    expect(game.score, greaterThan(0));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a rebuilt table's bucket goes on emptying where the one it "
      'replaces left off', (tester) async {
    tester.view
      ..physicalSize = const Size(1000, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = await pumpGame(tester);
    final left = partsOf<BucketComponent>(game).first;
    // Two balls of a quarter of the left bucket's area each fill it.
    final inner = left.inner;
    final rx = inner.width / 2;
    final ry = math.min(rx, inner.height);
    final area = inner.width * (inner.height - ry) + math.pi * rx * ry / 2;
    final radius = math.sqrt(area / 4 / math.pi);
    final balls = [
      for (final side in [-1, 1])
        Ball(
          inner.center.toVector2() + Vector2(side * 1.1 * radius, 0),
          Vector2.zero(),
          radius: radius,
          color: ExampleColors.slate,
        ),
    ];
    balls.forEach(game.addBody);
    for (var i = 0; i < 600 && !left.full; i++) {
      await pumpFrames(tester, 1);
    }
    expect(left.full, isTrue);
    expect(left.level, 1);
    // Two seconds into emptying.
    await pumpFrames(tester, 125);
    // Larger, so that the balls fit the new bucket too.
    tester.view.physicalSize = const Size(1100, 660);
    await pumpFrames(tester, 10);
    final rebuilt = partsOf<BucketComponent>(game).first;
    expect(rebuilt, isNot(same(left)));
    expect(rebuilt.full, isTrue);
    expect(rebuilt.level, 1);
    expect(balls.every(rebuilt.empties), isTrue);
    // Emptying takes 5 s in all, from when it began.
    var frames = 135;
    for (; frames < 400 && rebuilt.full; frames++) {
      await pumpFrames(tester, 1);
    }
    expect(frames * 0.016, closeTo(5, 0.05));
    expect(game.balls, isNot(contains(anyOf(balls))));
    // Emptied, as its level counted only the bodies it emptied.
    expect(rebuilt.level, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('drained energy ends the game, and a key starts a new one', (
    tester,
  ) async {
    final game = await pumpGame(tester);
    await press(tester, LogicalKeyboardKey.space);
    await pumpFrames(tester, 10);
    final [left, _] = partsOf<FlipperComponent>(game);
    final rest = left.body.angle;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
    game
      ..score = 100
      ..drainedArea = double.maxFinite;
    await pumpFrames(tester, 2);
    expect(textsOf(game), containsAll(['GAME OVER', 'ENERGY 0%']));
    expect(textsOf(game), contains('DROP 1'));

    // The table goes on: the held flipper falls back, and the bodies move.
    final positions = [
      for (final body in game.balls) body.body.position.clone(),
    ];
    await pumpFrames(tester, 60);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
    expect(left.body.angle, closeTo(rest, 0.1));
    expect([
      for (final (i, body) in game.balls.indexed)
        body.body.position != positions[i],
    ], contains(true));

    // A drained body takes no energy, and a body in a bucket doesn't count.
    game.drainedArea = 1e6;
    final bucket = partsOf<BucketComponent>(game).first;
    final drained = Ball(
      Vector2(0, game.size.y / 10),
      Vector2.zero(),
      radius: 1,
      color: ExampleColors.slate,
    );
    final kept = Ball(
      bucket.inner.center.toVector2(),
      Vector2.zero(),
      radius: 1,
      color: ExampleColors.slate,
    );
    game
      ..addBody(drained)
      ..addBody(kept);
    await pumpFrames(tester, 70);
    expect(drained.isMounted, isFalse);
    expect(game.drainedArea, 1e6);
    expect(bucket.counts(kept), isFalse);
    expect(game.score, 100);
    expect(textsOf(game), contains('DROP 1'));

    await press(tester, LogicalKeyboardKey.space);
    await pumpFrames(tester, 2);
    expect(
      textsOf(game),
      containsAll(['READY', 'ENERGY 100%', 'DROP 0', 'SCORE 0']),
    );
    expect(textsOf(game), isNot(contains('GAME OVER')));
    expect(bodiesOf(game), 0);
    await tester.pumpWidget(const SizedBox());
  });

  // At speed 0, a new renderer's game shows the same bodies and HUD.
  testWidgets('a new renderer goes on from where the game was', (
    tester,
  ) async {
    late RevolutePinballExample game;
    Widget story(SvgRenderer renderer, {double speed = 1}) => MaterialApp(
      home: GameStory<RevolutePinballExample, RevolutePinballSnapshot>(
        renderer: renderer,
        create: (status, from) => game = RevolutePinballExample.of(
          renderer,
          status,
          pieces: false,
          from: from,
        ),
        snapshot: (game) => game.snapshot,
        speed: speed,
      ),
    );
    await tester.pumpWidget(story(SvgRenderer.rasterizer));
    await pumpWhileLoading(tester, () => !game.isLoaded);
    await pumpFrames(tester, 10);
    await press(tester, LogicalKeyboardKey.space);
    await pumpFrames(tester, 60);
    partsOf<CircleShuffler>(game).single.reverse();
    game.score = 123;
    await tester.pumpWidget(story(SvgRenderer.rasterizer, speed: 0));
    await pumpFrames(tester, 1);
    final snapshot = game.snapshot;
    expect(snapshot.balls.length + snapshot.svgBodies.length, 10);

    for (final renderer in [
      SvgRenderer.rasterizerCanvas,
      SvgRenderer.rasterizerAtlas,
    ]) {
      final last = game;
      await tester.pumpWidget(story(renderer, speed: 0));
      await pumpWhileLoading(tester, () => !game.isLoaded);
      expect(game, isNot(same(last)));
      await pumpFrames(tester, 2);
      final next = game.snapshot;
      expect(next.wheel, snapshot.wheel, reason: renderer.label);
      expect(partsOf<CircleShuffler>(game).single.reversing, isTrue);
      expect(
        next.balls.map((b) => b.ball),
        snapshot.balls.map((b) => b.ball),
        reason: renderer.label,
      );
      expect(
        next.svgBodies.map((b) => b.svgBody),
        snapshot.svgBodies.map((b) => b.svgBody),
        reason: renderer.label,
      );
      expect(textsOf(game), containsAll(['DROP 1', 'SCORE 123']));
      expect(textsOf(game), isNot(contains('READY')));
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a resize builds the table again, for the new size, '
      'with as many Forge2D bodies', (tester) async {
    tester.view
      ..physicalSize = const Size(1200, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = await pumpGame(tester);
    final before = partsOf<FlipperComponent>(game).first.body.position.x;
    final bodies = game.world.bodies.length;
    // Narrower than the widest table, so that its width changes.
    tester.view.physicalSize = const Size(700, 800);
    await pumpFrames(tester, 10);
    final flippers = partsOf<FlipperComponent>(game);
    expect(flippers, hasLength(2));
    expect(partsOf<BucketComponent>(game), hasLength(2));
    expect(partsOf<CircleShuffler>(game), hasLength(1));
    expect(flippers.first.body.position.x, isNot(closeTo(before, 0.1)));
    expect(game.world.bodies, hasLength(bodies));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets("a rebuilt table's wheel goes on turning around as it was, at "
      'its new center', (tester) async {
    tester.view
      ..physicalSize = const Size(1200, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = await pumpGame(tester);
    final wheel = partsOf<CircleShuffler>(game).single..reverse();
    await pumpFrames(tester, 2);
    final turning = wheel.snapshot;
    expect(wheel.reversing, isTrue);
    // Shorter, so that the wheel's center moves.
    tester.view.physicalSize = const Size(1200, 600);
    CircleShuffler? rebuilt;
    for (var i = 0; i < 10 && rebuilt == null; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      rebuilt = partsOf<CircleShuffler>(
        game,
      ).where((other) => other != wheel && other.isLoaded).firstOrNull;
    }
    // From its first frame, it turns around its new center.
    final first = rebuilt!.body.position.clone();
    expect(first.y, isNot(closeTo(turning.body.position.y, 0.1)));
    await pumpFrames(tester, 10);
    expect(partsOf<CircleShuffler>(game).single, same(rebuilt));
    expect(rebuilt.body.position.distanceTo(first), lessThan(0.1));
    expect(rebuilt.reversing, isTrue);
    expect(rebuilt.snapshot.targetSpeed, turning.targetSpeed);
    expect(rebuilt.snapshot.motorSpeed, lessThan(turning.motorSpeed));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('on a phone, it zooms out, and the HUD sits below the table', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(411, 860)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = await pumpGame(tester);
    // At least 60 meters wide.
    expect(game.metersToPixels, closeTo(game.size.x / 60, 1e-6));
    // The flippers' lowest points are above the HUD's lines.
    final hud = [
      for (final text
          in game.camera.viewport.children.whereType<VectorTextComponent>())
        if (text.text != 'READY') text.toAbsoluteRect(),
    ];
    expect(hud, hasLength(4));
    final hudTop = hud.map((rect) => rect.top).reduce(math.min);
    for (final flipper in partsOf<FlipperComponent>(game)) {
      for (final v in flipper.outline) {
        final point = game.worldToScreen(flipper.body.worldPoint(v));
        expect(point.y, lessThan(hudTop));
      }
    }
    // The buckets are a fifth of the table's height deep, and the wheel's top
    // is level with their bottom.
    final ys = [
      for (final wall in partsOf<Wall>(game))
        for (final end in [wall.start, wall.end]) end.y,
    ];
    final height = ys.reduce(math.max) - ys.reduce(math.min);
    for (final bucket in partsOf<BucketComponent>(game)) {
      expect(bucket.inner.height, closeTo(0.2 * height, 1e-3));
    }
    final wheel = partsOf<CircleShuffler>(game).single;
    final wheelTop = wheel.body.position.y - wheel.scale * CircleShuffler.reach;
    for (final bucket in partsOf<BucketComponent>(game)) {
      expect(
        wheelTop,
        closeTo(bucket.inner.bottom + BucketComponent.thickness, 1e-3),
      );
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('in landscape, the HUD sits beside a narrower table', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(520, 250)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final game = await pumpGame(tester);
    // The walls are 0.9 to 1.2 times the table's height apart.
    final xs = [
      for (final wall in partsOf<Wall>(game))
        for (final end in [wall.start, wall.end]) end.x,
    ];
    final width = xs.reduce(math.max) - xs.reduce(math.min);
    const height = 45.0;
    expect(width, inInclusiveRange(0.9 * height, 1.2 * height));
    expect(width * game.metersToPixels, lessThan(game.size.x * 0.6));
    // The HUD fits beside the table, so the table takes the whole height.
    expect(game.metersToPixels, closeTo(game.size.y / height, 1e-6));
    final left = game.worldToScreen(Vector2(xs.reduce(math.min), 0)).x;
    final right = game.worldToScreen(Vector2(xs.reduce(math.max), 0)).x;
    for (final text
        in game.camera.viewport.children.whereType<VectorTextComponent>()) {
      if (text.text != 'READY') {
        final rect = text.toAbsoluteRect();
        expect(rect.right < left || rect.left > right, isTrue);
      }
    }
    // READY is scaled down to an eighth of the height.
    final ready = game.camera.viewport.children
        .whereType<VectorTextComponent>()
        .firstWhere((text) => text.text == 'READY');
    expect(ready.toAbsoluteRect().height, closeTo(game.size.y / 8, 0.5));
    await tester.pumpWidget(const SizedBox());
  });

  /// Returns the span of the walls' ends, in screen pixels.
  Rect wallsOnScreen(RevolutePinballExample game) {
    final ends = [
      for (final wall in partsOf<Wall>(game))
        for (final end in [wall.start, wall.end]) game.worldToScreen(end),
    ];
    return Rect.fromLTRB(
      ends.map((end) => end.x).reduce(math.min),
      ends.map((end) => end.y).reduce(math.min),
      ends.map((end) => end.x).reduce(math.max),
      ends.map((end) => end.y).reduce(math.max),
    );
  }

  testWidgets(
    'on a desktop, a wide table fills the game, and a tall one sits '
    'above the HUD',
    (tester) async {
      tester.view
        ..physicalSize = const Size(765, 654)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var game = await pumpGame(tester);
      expect(game.metersToPixels, 10);
      final walls = wallsOnScreen(game);
      expect(walls.left, closeTo(0, 1e-3));
      expect(walls.top, closeTo(0, 1e-3));
      expect(walls.right, closeTo(game.size.x, 1e-3));
      expect(walls.bottom, closeTo(game.size.y, 1e-3));
      await tester.pumpWidget(const SizedBox());

      tester.view.physicalSize = const Size(600, 800);
      game = await pumpGame(tester);
      final hudTop = game.camera.viewport.children
          .whereType<VectorTextComponent>()
          .where((text) => text.text != 'READY')
          .map((text) => text.toAbsoluteRect().top)
          .reduce(math.min);
      expect(wallsOnScreen(game).bottom, lessThan(hudTop));
      await tester.pumpWidget(const SizedBox());
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );
}
