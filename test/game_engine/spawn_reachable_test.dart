import 'dart:math' as math;

import 'package:echos_del_tiempo/game_engine/data/zones_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

/// Playtest v0.49.95 (worldgen.md § 6.9): an alerted elite in Pradera
/// Esmeralda stood in a pocket closed by trees. Every field enemy and
/// mission item must stand on a tile the party can walk to from the
/// floor's spawn.
Set<(int, int)> _reach(GameMap m, WorldPoint from) {
  bool open(int x, int y) {
    if (!m.contains(x, y)) return false;
    final c = m.tileAt(x, y);
    if (c == Tile.cracked || c == Tile.secretFloor) return true;
    return !WorldRules.isSolid(m, x, y, gateOpen: true, blockVoid: true);
  }

  final start = ((from.x / 16).floor(), (from.y / 16).floor());
  final seen = {start};
  final q = [start];
  for (var i = 0; i < q.length; i++) {
    final (x, y) = q[i];
    for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
      final n = (x + dx, y + dy);
      if (seen.contains(n) || !open(n.$1, n.$2)) continue;
      seen.add(n);
      q.add(n);
    }
  }
  return seen;
}

void main() {
  for (final zone in [1, 2]) {
    test('zona $zone: grupos, élites y objetos alcanzables', () {
      for (var seed = 1; seed <= 25; seed++) {
        final e = sessionEngine(zones: true, seed: seed);
        final s = inField(e, kZones[zone - 1].missionId!, profiles: [
          newProfile('J0', 'guerrero').copyWith(unlockedZone: 10),
        ]);
        final map = e.mapFor(s);
        final m = s.mission!;
        for (final fl in map.floors) {
          final r = _reach(map, fl.spawn);
          for (final en in m.enemies.where((x) => x.floor == fl.index)) {
            if (en.boss) continue;
            expect(
                r.contains(((en.homeX / 16).floor(), (en.homeY / 16).floor())),
                isTrue,
                reason: 'seed $seed floor ${fl.index} enemy ${en.id} '
                    'elite=${en.elite}');
          }
          for (final it in m.items.where((x) =>
              x.floor == fl.index &&
              (x.kind == MissionItemKind.fragment ||
                  x.kind == MissionItemKind.seal))) {
            expect(r.contains(((it.x / 16).floor(), (it.y / 16).floor())),
                isTrue,
                reason: 'seed $seed floor ${fl.index} item ${it.id} ${it.kind} ${map.tileAt((it.x / 16).floor(), (it.y / 16).floor())}');
          }
        }
      }
    });
  }

  test('la persecución rodea una fila de árboles (no empuja contra ella)',
      () {
    // Enemy at E, player at P, a row of trees between them with a gap
    // at the right end.
    final rows = [
      '##########',
      '#........#',
      '#...E....#',
      '#TTTTT.TT#',
      '#...P....#',
      '#........#',
      '##########',
    ].map((r) => r.replaceAll('E', '.').replaceAll('P', '.')).toList();
    final map = GameMap(
        width: 10,
        height: 7,
        rows: rows,
        theme: 'pradera',
        spawn: const WorldPoint(24, 24));
    double c(int t) => t * 16 + 8.0;
    final a = WorldRules.chaseAngle(map, c(4), c(2), c(4), c(5))!;
    // Not straight down into the trees: towards the gap (east).
    expect(math.cos(a), greaterThan(0.5));
    // Open ground: straight at the player.
    final b = WorldRules.chaseAngle(map, c(2), c(1), c(6), c(1))!;
    expect(b, closeTo(0, 1e-9));
    // Walled off completely: no chase.
    final shut = [...rows]..[3] = '##########';
    final m2 = GameMap(
        width: 10,
        height: 7,
        rows: shut,
        theme: 'pradera',
        spawn: const WorldPoint(24, 24));
    expect(WorldRules.chaseAngle(m2, c(4), c(2), c(4), c(5)), isNull);
  });
}
