import 'dart:io';
import 'dart:math' as math;

import 'package:flame/components.dart' show PositionComponent, TextComponent;
import 'package:flame/game.dart';
import 'package:flame_forge2d/flame_forge2d.dart' as forge2d;
import 'package:flame_rasterizer_example/commons/example_colors.dart';
import 'package:flame_rasterizer_example/commons/forge2d.dart';
import 'package:flame_rasterizer_example/commons/game_story.dart';
import 'package:flame_rasterizer_example/commons/material.dart';
import 'package:flame_rasterizer_example/commons/svg_renderers.dart';
import 'package:flame_rasterizer_example/commons/vector_text_component.dart';
import 'package:flame_rasterizer_example/stories/forge2d/revolute_joint_svgs_example.dart';
import 'package:flame_vector_rasterizer/flame_vector_rasterizer.dart';
import 'package:flutter_test/flutter_test.dart';

import 'pump_while_loading.dart';

/// The smallest [Forge2DExampleGame]: a physics world with one ball.
class _WorldGame({required super.status})
    extends Forge2DExampleGame
    with PathComponents<Forge2DExampleWorld>, FlamePathComponents {
  this : super(world: Forge2DExampleWorld());

  @override
  String get rendererText => '';

  @override
  Iterable<String> get rendererStats => const [];

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    world.add(
      Ball(
        Vector2.zero(),
        Vector2.zero(),
        radius: 1,
        color: ExampleColors.slate,
      ),
    );
  }
}

/// Pumps [widget], and waits for [game] to load.
Future<void> pumpGame(
  WidgetTester tester,
  Widget widget,
  FlameGame Function() game,
) async {
  await tester.pumpWidget(widget);
  // The game's assets and Box2D load outside the test's fake time.
  await pumpWhileLoading(tester, () => !game().isLoaded);
  expect(game().isLoaded, isTrue);
}

void main() {
  setUpAll(forge2d.initializeForge2D);

  test("each SVG's convex pieces fit Box2D", () {
    final world = forge2d.World();
    addTearDown(world.destroy);
    for (final name in randomSvgNames) {
      final outline = SvgOutline.fromSvg(
        File('assets/svgs/$name.svg').readAsBytesSync(),
      );
      for (final side in [3.0, 3.1, 3.2, 3.3, 3.4, 3.5]) {
        final rect = outline.rect;
        final size =
            Vector2(rect.width, rect.height) *
            (side / math.max(rect.width, rect.height));
        final pieces = convexPiecesOf(outline, size);
        expect(pieces, isNotEmpty);
        final body = world.createBody(
          forge2d.BodyDef(type: forge2d.BodyType.dynamic),
        );
        for (final piece in pieces) {
          expect(piece.length, inInclusiveRange(3, 8));
          // flame_forge2d warns about smaller shapes.
          expect(
            pieceSide(piece),
            greaterThanOrEqualTo(0.1),
            reason: '$name at $side m',
          );
          // Box2D throws if the hull that it makes of the piece is degenerate.
          body.createShape(forge2d.Polygon(piece), forge2d.ShapeDef());
        }
        body.destroy();
      }
    }
  });

  // Tests run without Impeller, so flame_vector_rasterizer draws with
  // vector_rasterizer's canvas renderer.
  testWidgets('a tap drops 15 bodies, all drawn in one run, Pieces too', (
    tester,
  ) async {
    late RevoluteJointSvgsExample game;
    Widget story({bool pieces = false}) => MaterialApp(
      home: GameStory<RevoluteJointSvgsExample, Never>(
        renderer: SvgRenderer.rasterizer,
        create: (status, _) => game = RevoluteJointSvgsExample.of(
          (renderer: SvgRenderer.rasterizer, pieces: pieces),
          status,
          random: math.Random(1),
        ),
        update: (game) => game.pieces = pieces,
      ),
    );
    await pumpGame(tester, story(), () => game);
    await tester.pump(const Duration(milliseconds: 16));
    final rect = tester.getRect(
      find.byType(GameWidget<RevoluteJointSvgsExample>),
    );
    expect(game.snapshot.wheel!.targetSpeed, greaterThan(0));
    await tester.tapAt(Offset(rect.center.dx, rect.top + 60));
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(game.svgBodies.length + game.balls.length, 15);
    // The first tap reverses the wheel too.
    expect(game.snapshot.wheel!.targetSpeed, lessThan(0));
    // The SVGs are sized in pixels, for flame_svg's fixed cache mode, and
    // scaled back to meters.
    for (final body in game.svgBodies) {
      final svg = body.children.whereType<PositionComponent>().single;
      expect(svg.size, body.size * game.metersToPixels);
      expect(svg.scaledSize.x, closeTo(body.size.x, 1e-6));
      expect(svg.scaledSize.y, closeTo(body.size.y, 1e-6));
    }
    final arena = Rect.fromCenter(
      center: Offset.zero,
      width: game.size.x / game.metersToPixels,
      height: game.size.y / game.metersToPixels,
    );
    for (final body in [...game.svgBodies, ...game.balls]) {
      final position = body.body.position;
      expect(arena.contains(Offset(position.x, position.y)), isTrue);
    }
    expect(find.textContaining('Canvas (noImpeller) · '), findsOneWidget);
    // An entry for each body: the SVGs, and the other bodies' paths.
    const bodies = 15 + 7;
    expect(find.textContaining('1 run, $bodies entries'), findsOneWidget);
    expect(find.textContaining('${game.balls.length} balls, '), findsOneWidget);
    // The bodies dropped, plus the 4 walls, the 2 ramps and the wheel.
    expect(
      game.camera.viewport.children.whereType<TextComponent>().map(
        (text) => text.text,
      ),
      contains('Bodies: $bodies'),
    );

    // Each SVG body's pieces draw over it, in the same run.
    await tester.pumpWidget(story(pieces: true));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(game.pieces, isTrue);
    final pieces = bodies + game.svgBodies.length;
    expect(find.textContaining('1 run, $pieces entries'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  // At speed 0, a new renderer's game shows the same bodies, where the old
  // game's were, and hands the same snapshot on to the next game. It's the
  // only test here with flame_svg, which shares its loads between tests.
  testWidgets('a new renderer goes on from where the bodies were', (
    tester,
  ) async {
    late RevoluteJointSvgsExample game;
    Widget story(SvgRenderer renderer, {double speed = 1}) => MaterialApp(
      home: GameStory<RevoluteJointSvgsExample, RevoluteJointSvgsSnapshot>(
        renderer: renderer,
        create: (status, from) => game = RevoluteJointSvgsExample.of(
          (renderer: renderer, pieces: false),
          status,
          random: math.Random(1),
          from: from,
        ),
        snapshot: (game) => game.snapshot,
        speed: speed,
      ),
    );
    await pumpGame(tester, story(SvgRenderer.rasterizer), () => game);
    await tester.pump(const Duration(milliseconds: 16));
    final rect = tester.getRect(
      find.byType(GameWidget<RevoluteJointSvgsExample>),
    );
    await tester.tapAt(Offset(rect.center.dx, rect.top + 60));
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpWidget(story(SvgRenderer.rasterizer, speed: 0));
    await tester.pump(const Duration(milliseconds: 16));
    var last = game;
    final snapshot = last.snapshot;
    expect(snapshot.wheel, isNotNull);
    expect(snapshot.balls.length + snapshot.svgBodies.length, 15);

    for (final renderer in [
      SvgRenderer.rasterizerCanvas,
      SvgRenderer.flameSvg,
      SvgRenderer.rasterizer,
    ]) {
      await pumpGame(tester, story(renderer, speed: 0), () => game);
      expect(game, isNot(same(last)));
      expect(last.isAttached, isFalse);
      for (var i = 0; i < 2; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final next = game.snapshot;
      expect(next.wheel, snapshot.wheel, reason: renderer.label);
      expect(next.balls, snapshot.balls, reason: renderer.label);
      expect(next.svgBodies, snapshot.svgBodies, reason: renderer.label);
      expect(next.tint, snapshot.tint);
      expect(
        game.camera.viewport.children.whereType<TextComponent>().map(
          (text) => text.text,
        ),
        contains('Bodies: ${15 + 7}'),
      );
      last = game;
    }
    await tester.pumpWidget(const SizedBox());
  });

  // 25 meters down, the wheel would reach past the bottom wall in games
  // shorter than about 650 pixels. The game raises the wheel in short games,
  // and the wheel passes through the walls, so it keeps turning.
  for (final height in [300.0, 500.0, 700.0]) {
    testWidgets('the wheel turns in a game $height pixels high', (
      tester,
    ) async {
      tester.view
        ..physicalSize = Size(800, height)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late RevoluteJointSvgsExample game;
      await pumpGame(
        tester,
        MaterialApp(
          home: GameStory<RevoluteJointSvgsExample, Never>(
            renderer: SvgRenderer.rasterizer,
            create: (status, _) => game = RevoluteJointSvgsExample.of(
              (renderer: SvgRenderer.rasterizer, pieces: false),
              status,
              random: math.Random(1),
            ),
          ),
        ),
        () => game,
      );
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final wheel = game.snapshot.wheel!.body;
      // Minus the motor's speed, as the joint's first body is the wheel and
      // its second the ground.
      expect(wheel.angularVelocity, closeTo(-math.pi, 0.01));
      final bottom = game.size.y / game.metersToPixels / 2;
      expect(wheel.position.y, lessThan(bottom));
      await tester.pumpWidget(const SizedBox());
    });
  }

  // Box2D has room for 128 worlds at once, so each game must destroy its own.
  testWidgets('new games, one after another, have room for their worlds', (
    tester,
  ) async {
    for (var i = 0; i < 130; i++) {
      final game = _WorldGame(status: ValueNotifier(''));
      await pumpGame(
        tester,
        MaterialApp(
          home: GameWidget(key: ValueKey(i), game: game),
        ),
        () => game,
      );
      expect(game.world.physicsWorld.isValid, isTrue, reason: 'game $i');
    }
    await tester.pumpWidget(const SizedBox());
  });
}
