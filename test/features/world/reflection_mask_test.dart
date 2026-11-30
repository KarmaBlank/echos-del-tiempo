import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/core/settings/graphics.dart';
import 'package:echos_del_tiempo/features/world/presentation/map/tile_painter.dart';
import 'package:echos_del_tiempo/features/world/presentation/map/water_reflection_layer.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:echos_del_tiempo/game_engine/rules/reflection_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'reflection_scene.dart';

/// docs/specs/water_reflections.md § 1.6: dock water reflects like the
/// lake, its planks never do; docks and flat ground are never mirrored.
void main() {
  // 12 × 10: land rows 0-3 (a tree and a lamp on the shore), a fishing
  // dock at (5, 4) on the first water row, water rows 4-9.
  GameMap dockLake() {
    final rows = <String>[];
    for (var y = 0; y < 10; y++) {
      final b = StringBuffer();
      for (var x = 0; x < 12; x++) {
        if (y < 4) {
          b.write(y == 3 && x == 9
              ? Tile.lanternLit
              : y == 3 && x == 1
                  ? Tile.tree
                  : Tile.grass);
        } else if (y == 4 && x == 5) {
          b.write(Tile.fishing);
        } else {
          b.write(Tile.water);
        }
      }
      rows.add(b.toString());
    }
    return GameMap(
        width: 12,
        height: 10,
        rows: rows,
        theme: 'pradera',
        spawn: const WorldPoint(0, 0),
        lobby: true);
  }

  const view = Rect.fromLTWH(0, 0, 192, 160);
  const magenta = Color(0xFFFF00FF);

  void build(WaterReflectionLayer layer, GameMap map) {
    final rec = ui.PictureRecorder();
    layer.draw(Canvas(rec), map, view,
        t: 0,
        darkness: 0,
        cover: 0,
        field: const Size(192, 160),
        actors: const [],
        roofed: (_, __) => false);
    rec.endRecording().dispose();
  }

  /// Whether pixel (x, y) is dock wood.
  bool wood(GameMap map, int x, int y) =>
      map.tileAt(x ~/ 16, y ~/ 16) == Tile.fishing &&
      TilePainter.dockPlanks.contains(Offset(x % 16 + 0.5, y % 16 + 0.5));

  /// The same lake with open water instead of the dock.
  GameMap openLake() {
    final m = dockLake();
    return GameMap(
        width: m.width,
        height: m.height,
        rows: [for (final r in m.rows) r.replaceAll(Tile.fishing, Tile.water)],
        theme: m.theme,
        spawn: m.spawn,
        lobby: true);
  }

  /// Draws the reflection pass only (no tiles, no sky) and returns its
  /// RGBA bytes.
  Future<ByteData> pass(WidgetTester tester, GameMap map,
      List<ReflectedActor> actors, WaterReflectionLayer layer,
      {bool sky = false,
      double t = 0,
      double darkness = 0,
      bool lights = false}) async {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    layer.draw(c, map, view,
        t: t,
        darkness: darkness,
        cover: sky ? 0.8 : 0,
        field: const Size(192, 160),
        actors: actors,
        roofed: (_, __) => false,
        sky: sky);
    if (lights) {
      layer.drawLights(c, view,
          lights: const [
            (x: 5 * 16 + 8.0, y: 4 * 16 - 2.0, color: Color(0xFFFFD9A0)),
          ],
          t: t,
          darkness: darkness);
    }
    final pic = rec.endRecording();
    final img = pic.toImageSync(192, 160);
    pic.dispose();
    late ByteData data;
    await tester.runAsync(() async =>
        data = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!);
    img.dispose();
    return data;
  }

  int alphaAt(ByteData d, int x, int y) => d.getUint8((y * 192 + x) * 4 + 3);

  ReflectedActor block(double x, double y) => (
        x: x,
        y: y,
        moving: false,
        onWater: false,
        draw: (c) => c.drawRect(
            Rect.fromLTWH(x - 6, y - 24, 12, 24), Paint()..color = magenta),
      );

  test('the water of a dock tile is the same water as the lake', () {
    final map = dockLake();
    final layer = reflectionLayer(TilePainter());
    build(layer, map);
    expect(layer.kindAt(5, 4), WaterKind.clear);
    expect(layer.kindAt(4, 4), WaterKind.clear);
    expect(layer.kindAt(5, 5), WaterKind.clear);
    expect(layer.kindAt(5, 3), WaterKind.none);
    expect(layer.reflectsSky(5 * 16 + 8, 4 * 16 + 8), isTrue);
    layer.dispose();
  });

  testWidgets('no reflection pixel lands on the wood or the shore',
      (tester) async {
    final map = dockLake();
    final layer = reflectionLayer(TilePainter());
    // A player on the shore right above the dock, another beside it.
    final d = await pass(tester, map,
        [block(5 * 16 + 8, 4 * 16 - 1), block(3 * 16 + 8, 63)], layer);
    var water = 0;
    for (var y = 0; y < 160; y++) {
      for (var x = 0; x < 192; x++) {
        final a = alphaAt(d, x, y);
        final ch = map.tileAt(x ~/ 16, y ~/ 16);
        if (!ReflectionRules.isWater(ch) || wood(map, x, y)) {
          expect(a, 0, reason: 'reflection at ($x, $y) on $ch');
        } else if (a > 0) {
          water++;
        }
      }
    }
    expect(water, greaterThan(0));
    expect(layer.lastActors, 2);
    layer.dispose();
  });

  for (final level in [ReflectionLevel.high, ReflectionLevel.low]) {
    for (final dark in [0.0, 0.5, 1.0]) {
      testWidgets(
          'dock water matches open water, the wood stays clean '
          '(${level.name}, darkness $dark)', (tester) async {
        final actors = [
          block(5 * 16 + 8, 4 * 16 - 1),
          block(5 * 16 + 8, 4 * 16 + 10),
        ];
        Future<ByteData> shot(GameMap map) async {
          final layer = reflectionLayer(TilePainter())..level = level;
          final d = await pass(tester, map, actors, layer,
              sky: true, t: 1.7, darkness: dark, lights: true);
          layer.dispose();
          return d;
        }

        final map = dockLake();
        final dock = await shot(map), open = await shot(openLake());
        for (var y = 0; y < 160; y++) {
          for (var x = 0; x < 192; x++) {
            final o = (y * 192 + x) * 4;
            if (wood(map, x, y)) {
              expect(dock.getUint32(o), 0, reason: 'wood ($x, $y)');
            } else {
              expect(dock.getUint32(o), open.getUint32(o),
                  reason: 'water ($x, $y)');
            }
          }
        }
      });
    }
  }

  testWidgets('a dock tile is painted on the same animated water',
      (tester) async {
    Future<ByteData> tile(String ch, double t) async {
      final img = record(16, 16, (c) => TilePainter().draw(
          c, ch, 0, 0, 'pradera', 5, 4,
          t: t, gateOpen: false, lobby: true, at: (_, __) => Tile.water));
      late ByteData d;
      await tester.runAsync(() async =>
          d = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!);
      img.dispose();
      return d;
    }

    for (final t in [0.0, 250.0, 500.0, 750.0]) {
      final dock = await tile(Tile.fishing, t);
      final lake = await tile(Tile.water, t);
      for (var y = 0; y < 16; y++) {
        for (var x = 0; x < 16; x++) {
          // Below the planks only the float and its foam differ.
          if (y >= 10 && x >= 5 && x < 11) continue;
          if (TilePainter.dockPlanks.contains(Offset(x + 0.5, y + 0.5))) {
            continue;
          }
          final o = (y * 16 + x) * 4;
          expect(dock.getUint32(o), lake.getUint32(o),
              reason: 'pixel ($x, $y) at $t');
        }
      }
    }
  });

  test('a dock tile is never mirrored as a shore prop', () {
    expect(ReflectionRules.mirrorsAsProp(Tile.fishing, const {}), isFalse);
    expect(ReflectionRules.mirrorsAsProp(Tile.bridge, const {}), isFalse);
    expect(ReflectionRules.mirrorsAsProp(Tile.water, const {}), isFalse);
    expect(ReflectionRules.mirrorsAsProp(Tile.tree, const {}), isTrue);
    expect(ReflectionRules.mirrorsAsProp(Tile.lanternLit, const {}), isTrue);
    expect(ReflectionRules.mirrorsAsProp(Tile.grass, const {Tile.grass}),
        isFalse);

    // Shore build: the water around and under the dock mirrors the tree
    // and the lamp above, never the dock itself.
    final map = dockLake();
    final layer = reflectionLayer(TilePainter());
    build(layer, map);
    expect(layer.debugShoreProps, isNotEmpty);
    for (final (x, y) in layer.debugShoreProps) {
      expect(map.tileAt(x, y), isNot(Tile.fishing));
    }
    expect(
        layer.debugShoreProps.any((p) => map.tileAt(p.$1, p.$2) == Tile.tree),
        isTrue);
    layer.dispose();
  });

  testWidgets('a player on the dock reflects in the water, never on the wood',
      (tester) async {
    final map = dockLake();
    final layer = reflectionLayer(TilePainter());
    const fx = 5 * 16 + 8.0, fy = 4 * 16 + 10.0;
    final d = await pass(tester, map, [block(fx, fy)], layer);
    // The water line is under their feet, covered by the wood.
    final line = ReflectionRules.actorLine(fx, fy, layer.kindAt);
    expect(line, fy);
    // Nothing drawn on the planks.
    for (var y = 4 * 16; y < 5 * 16; y++) {
      for (var x = 5 * 16; x < 6 * 16; x++) {
        if (wood(map, x, y)) expect(alphaAt(d, x, y), 0);
      }
    }
    // Under it only the mirrored player (magenta, tinted), never wood.
    var player = 0;
    for (var y = 5 * 16; y < 6 * 16; y++) {
      for (var x = 5 * 16; x < 6 * 16; x++) {
        final o = (y * 192 + x) * 4;
        if (d.getUint8(o + 3) == 0) continue;
        final r = d.getUint8(o), g = d.getUint8(o + 1), b = d.getUint8(o + 2);
        expect(r > g && b > g, isTrue, reason: 'pixel ($x, $y) = $r,$g,$b');
        player++;
      }
    }
    expect(player, greaterThan(0));
    layer.dispose();
  });

  testWidgets('a town prop on plain grass mirrors, lit or not',
      (tester) async {
    Future<int> magentaPixels(ShoreProps props) async {
      final layer = reflectionLayer(TilePainter());
      final rec = ui.PictureRecorder();
      layer.draw(Canvas(rec), openLake(), view,
          t: 0,
          darkness: 0,
          cover: 0,
          field: const Size(192, 160),
          actors: const [],
          roofed: (_, __) => false,
          sky: false,
          props: () => props);
      final pic = rec.endRecording();
      final img = pic.toImageSync(192, 160);
      pic.dispose();
      late ByteData d;
      await tester.runAsync(() async =>
          d = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!);
      img.dispose();
      layer.dispose();
      var n = 0;
      for (var y = 4 * 16; y < 6 * 16; y++) {
        for (var x = 6 * 16; x < 7 * 16; x++) {
          final o = (y * 192 + x) * 4;
          if (d.getUint8(o) > d.getUint8(o + 1) + 40) n++;
        }
      }
      return n;
    }

    expect(await magentaPixels(const {}), 0);
    expect(
        await magentaPixels({
          (6, 3): (c) => c.drawRect(const Rect.fromLTWH(98, 48, 12, 16),
              Paint()..color = magenta),
        }),
        greaterThan(60));
  });

  testWidgets('far from the water only the head shows; nearer, more body',
      (tester) async {
    const fx = 2 * 16 + 8.0;
    final map = openLake();
    // Head (top 8 px) green, body red: 24 px tall.
    ReflectedActor hero(double fy) => (
          x: fx,
          y: fy,
          moving: false,
          onWater: false,
          draw: (c) => c
            ..drawRect(Rect.fromLTWH(fx - 6, fy - 24, 12, 24),
                Paint()..color = const Color(0xFFFF0000))
            ..drawRect(Rect.fromLTWH(fx - 6, fy - 24, 12, 8),
                Paint()..color = const Color(0xFF00FF00)),
        );
    Future<(int, int)> rows(double gap) async {
      final layer = reflectionLayer(TilePainter());
      final d = await pass(tester, map, [hero(4 * 16 - gap)], layer);
      layer.dispose();
      var head = 0, body = 0;
      for (var y = 4 * 16; y < 4 * 16 + 48; y++) {
        final o = (y * 192 + fx.toInt()) * 4;
        final red = d.getUint8(o), green = d.getUint8(o + 1);
        final blue = d.getUint8(o + 2);
        if (green > red + 40 && green > blue) head++;
        if (red > green + 20) body++;
      }
      return (head, body);
    }

    expect(await rows(0), (8, 16));
    expect(await rows(8), (8, 8));
    expect(await rows(16), (8, 0));
    expect(await rows(20), (4, 0));
    expect(await rows(24), (0, 0));
  });
}
