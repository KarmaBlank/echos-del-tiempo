import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/features/world/presentation/map/tile_painter.dart';
import 'package:echos_del_tiempo/features/world/presentation/map/water_reflection_layer.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:echos_del_tiempo/game_engine/rules/reflection_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'reflection_scene.dart';

/// docs/specs/water_reflections.md § 1.6: reflections only on open water;
/// docks and flat ground are never mirrored.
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

  /// Draws the reflection pass only (no tiles, no sky) and returns its
  /// RGBA bytes.
  Future<ByteData> pass(WidgetTester tester, GameMap map,
      List<ReflectedActor> actors, WaterReflectionLayer layer) async {
    final rec = ui.PictureRecorder();
    layer.draw(Canvas(rec), map, view,
        t: 0,
        darkness: 0,
        cover: 0,
        field: const Size(192, 160),
        actors: actors,
        roofed: (_, __) => false,
        sky: false);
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

  test('the mask is open water only: a fishing dock is not water', () {
    final map = dockLake();
    final layer = reflectionLayer(TilePainter());
    build(layer, map);
    expect(layer.kindAt(5, 4), WaterKind.none);
    expect(layer.kindAt(4, 4), WaterKind.clear);
    expect(layer.kindAt(5, 5), WaterKind.clear);
    expect(layer.kindAt(5, 3), WaterKind.none);
    expect(layer.reflectsSky(5 * 16 + 8, 4 * 16 + 8), isFalse);
    layer.dispose();
  });

  testWidgets('no reflection pixel lands on the dock or the shore',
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
        if (ch != Tile.water) {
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

  testWidgets('a player on the dock reflects without the plank',
      (tester) async {
    final map = dockLake();
    final layer = reflectionLayer(TilePainter());
    const fx = 5 * 16 + 8.0, fy = 4 * 16 + 10.0;
    final d = await pass(tester, map, [block(fx, fy)], layer);
    // The water line is the first open water below the dock.
    final line = ReflectionRules.actorLine(fx, fy, layer.kindAt);
    expect(line, isNotNull);
    expect(line!.$1, 5 * 16.0);
    // Nothing drawn on the dock tile.
    for (var y = 4 * 16; y < 5 * 16; y++) {
      for (var x = 5 * 16; x < 6 * 16; x++) {
        expect(alphaAt(d, x, y), 0);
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
}
