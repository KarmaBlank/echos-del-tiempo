import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/rules/biome_regions.dart';
import 'package:echos_del_tiempo/game_engine/rules/session_engine.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

/// Loot always lands where its owner can walk (docs/specs/loot.md § 4c).
void main() {
  GameMap map(List<String> rows) => GameMap(
      width: rows.first.length,
      height: rows.length,
      rows: rows,
      theme: 'pradera',
      spawn: const WorldPoint(0, 0),
      lobby: true);
  WorldPoint mid(int x, int y) => WorldPoint(x * 16 + 8.0, y * 16 + 8.0);
  (int, int) tile(WorldPoint p) => ((p.x / 16).floor(), (p.y / 16).floor());
  const wall = Tile.wall, floor = Tile.floor;
  // '#' wall, '.' floor, ' ' void, 'G' gate.
  GameMap draw(List<String> rows) => map([
        for (final r in rows)
          r
              .split('')
              .map((c) => switch (c) {
                    '#' => wall,
                    '.' => floor,
                    'G' => Tile.gate,
                    _ => Tile.voidTile,
                  })
              .join()
      ]);

  test('libre y alcanzable: queda en su lugar exacto', () {
    final p = WorldRules.dropSpot(
        draw(['#####', '#...#', '#####']), 51, 21, mid(1, 1));
    expect((p.x, p.y), (51, 21));
  });

  test('en una pared o en el vacío: al tile alcanzable más cercano', () {
    for (final top in ['#####', '#   #']) {
      final m = draw([top, '#...#', '#####']);
      expect(tile(WorldRules.dropSpot(m, 40, 10, mid(1, 1))), (2, 1));
    }
  });

  test('libre pero encerrado: del lado del jugador', () {
    final m = draw(['#######', '#..#..#', '#######']);
    expect(tile(WorldRules.dropSpot(m, 68, 24, mid(1, 1))), (2, 1));
  });

  test('una puerta cerrada separa; abierta, no', () {
    final m = draw(['#######', '#..G..#', '#######']);
    expect(tile(WorldRules.dropSpot(m, 68, 24, mid(1, 1))), (2, 1));
    expect(
        tile(WorldRules.dropSpot(m, 68, 24, mid(1, 1), gateOpen: true)),
        (4, 1));
  });

  test('sin nada alcanzable cerca: ni en algo sólido ni en el vacío', () {
    final m = draw(['############  ', '#..#########.#', '##############']);
    expect(tile(WorldRules.dropSpot(m, 200, 24, mid(1, 1))), (12, 1));
    expect(tile(WorldRules.dropSpot(m, 200, 40, mid(1, 1))), (12, 1));
  });

  test('en una pared de un mapa enorme no recorre todo el mapa', () {
    final m = draw([
      for (var y = 0; y < 112; y++)
        y == 50 ? '${'.' * 70}#${'.' * 79}' : '.' * 150
    ]);
    final sw = Stopwatch()..start();
    for (var i = 0; i < 40; i++) {
      WorldRules.dropSpot(m, 70 * 16 + 8, 50 * 16 + 8, mid(70, 51));
    }
    // ignore: avoid_print
    print('40 drops in a wall: ${sw.elapsedMilliseconds} ms');
    expect(sw.elapsedMilliseconds, lessThan(1000));
  });

  test('cofres de bioma: todo su botín se puede levantar', () {
    addTearDown(() => BiomeRegions.bind(0));
    var chests = 0, drops = 0;
    for (final seed in [0, 7, 4242]) {
      BiomeRegions.bind(seed);
      for (final biome in kBiomeLayouts.keys.toList()) {
        final e = sessionEngine(zones: true, groundLoot: true);
        final start = e
            .addPlayer(e.create(), 'p0',
                newProfile('Ana', 'guerrero').copyWith(unlockedZone: 5))!
            .state;
        start.place = biome;
        final m = e.mapFor(start);
        final spots = biomeLayout(biome)!.chestSpots;
        for (var i = 0; i < spots.length; i++) {
          final (cx, cy) = spots[i];
          for (final (dx, dy) in const [(0, 1), (1, 0), (-1, 0), (0, -1)]) {
            final at = mid(cx + dx, cy + dy);
            if (WorldRules.collides(m, at.x, at.y)) continue;
            final s = start.copy();
            s.players['p0']!
              ..x = at.x
              ..y = at.y;
            final out = e.apply(s, 'p0', WildLootAction(i));
            expect(out, isNotNull);
            chests++;
            for (final g in out!.state.ground) {
              drops++;
              final why = '$biome seed $seed chest $i';
              // Reachable: dropSpot leaves it where it is.
              final again = WorldRules.dropSpot(m, g.x, g.y, at);
              expect((again.x, again.y), (g.x, g.y), reason: why);
              final (tx, ty) = tile(WorldPoint(g.x, g.y));
              final c = mid(tx, ty);
              expect(WorldRules.collides(m, c.x, c.y), isFalse, reason: why);
              expect(WorldRules.distance(c.x, c.y, g.x, g.y),
                  lessThan(SessionEngine.pickupRange),
                  reason: why);
            }
          }
        }
      }
    }
    expect(chests, greaterThan(0));
    expect(drops, greaterThan(0));
  });
}
