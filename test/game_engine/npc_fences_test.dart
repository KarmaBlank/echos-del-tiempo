import 'dart:math' as math;

import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/construction_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/renown_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/town_layout.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/map_generator.dart';
import 'package:echos_del_tiempo/game_engine/rules/renown_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/resident_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/resident_walk_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_dressing_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_npc_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_plan.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// Nobody of the town walks through a fence (overworld_biomes.md
/// § 10.1.1). Whole routes, not only where they stop.
void main() {
  const housed = ['ilda', 'brann'];
  const homeless = ['oren', 'kael'];

  /// A grown town (drawn fences, posts, well and board) with two villagers
  /// with a house and two without.
  TownState grown() {
    var s = const TownState();
    for (final id in housed) {
      TownState? next;
      for (var y = 2; y < 12 && next == null; y++) {
        for (var x = 2; x < 24 && next == null; x++) {
          next = TownRules.place(s, kCasaId, x, y).town;
        }
      }
      final free = next!.builds
          .lastWhere((b) => b.kind == BuildKind.casa && b.resident == null);
      s = next
          .withBuild(free.copyWith(resident: id))
          .withResident(ResidentState(id, invited: true, house: 1));
    }
    for (final id in homeless) {
      s = s.withResident(ResidentState(id, invited: true));
    }
    return s.copyWith(
        renown: RenownState(
            zones: {for (var i = 0; i < 12; i++) i},
            rifts: 999,
            lore: 999,
            tourneys: 999));
  }

  /// Checks the route of [pos] every 0.1 s: never on a blocked tile, never
  /// off the walkable map and never a jump. Returns the tiles it stepped.
  Set<(int, int)> follow(
      TownState s, (double, double) Function(double t) pos, String why,
      {double until = 900}) {
    final map = MapGenerator.town(s);
    final solid = TownNpcRules.solids(s);
    final (ox, oy) = s.origin;
    final seen = <(int, int)>{};
    (double, double)? last;
    for (var t = 0.0; t < until; t += 0.1) {
      final (x, y) = pos(t);
      final mx = (x / 16).floor(), my = (y / 16).floor();
      final c = (mx - ox, my - oy);
      expect(solid, isNot(contains(c)), reason: '$why a los $t s');
      expect(Tile.isWalkable(map.tileAt(mx, my)), isTrue,
          reason: '$why a los $t s en $c');
      if (last case (final lx, final ly)) {
        expect(math.max((x - lx).abs(), (y - ly).abs()), lessThan(6),
            reason: '$why saltó a los $t s');
      }
      last = (x, y);
      seen.add(c);
    }
    return seen;
  }

  test('lo que se dibuja parado en el piso frena a los habitantes', () {
    final s = grown();
    expect(RenownRules.townTier(s).index, greaterThanOrEqualTo(2));
    final (ox, oy) = s.origin;
    final l = TownDressingRules.layout(MapGenerator.town(s),
        TownDressingRules.select(s, s.sky.day),
        ox: ox, oy: oy);
    expect(l.fences, isNotEmpty);
    expect(l.well, isNotNull);
    expect(
        TownNpcRules.solids(s),
        containsAll([
          for (final (x, y) in [...l.fences, ...l.lamps, l.well!])
            (x - ox, y - oy),
        ]));
  });

  test('con y sin casa, de día: toda la ruta sin pisar vallas', () {
    final s = grown();
    for (final id in [...housed, ...homeless]) {
      final seen = follow(
          s, (t) => ResidentRules.position(s, id, t, night: false)!, id);
      expect(seen.length, greaterThan(3), reason: id);
    }
  });

  test('cambiar de nivel de pueblo cambia por dónde pasan', () {
    final s = grown();
    final small = s.copyWith(renown: const RenownState());
    expect(TownNpcRules.keyOf(small), isNot(TownNpcRules.keyOf(s)));
    expect(TownNpcRules.solids(small).length,
        lessThan(TownNpcRules.solids(s).length));
    expect(kRenown.townTiers, isNotEmpty);
  });

  test('de noche y con su lugar tapado por vallas', () {
    final base = grown();
    final f = TownPlan.landmarkOf(base, TownSpot.fountain);
    for (final covered in [false, true]) {
      final s = base.copyWith(decor: [
        if (covered)
          for (var x = f.x - 1; x <= f.x + f.w; x++) ('fence', x, f.y + f.h),
      ]);
      for (final id in homeless) {
        follow(s, (t) => ResidentRules.position(s, id, t, night: true)!,
            '$id tapado=$covered');
      }
      for (final npc in kBiomeNpcs) {
        for (final o in npc.nightOutings) {
          final at = ResidentRules.nightTarget(s, 'ilda', o);
          follow(s, (t) => ResidentWalkRules.nightSpot(s, 'ilda', at, t),
              '${npc.id} ${o.id} tapado=$covered',
              until: 40);
        }
      }
    }
  });

  test('una valla encierra; una puerta o un hueco dejan pasar', () {
    final base = grown();
    final home = base.houseOf('ilda')!.bounds;
    final door = TownPlan.doorOf(home);
    final ring = home.inflate(3);
    bool inside((int, int) c) =>
        c.$1 > ring.x &&
        c.$1 < ring.right - 1 &&
        c.$2 > ring.y &&
        c.$2 < ring.bottom - 1;
    TownState fenced(String? at) => base.copyWith(decor: [
          for (var y = ring.y; y < ring.bottom; y++)
            for (var x = ring.x; x < ring.right; x++)
              if (!inside((x, y)))
                if ((x, y) != (door.$1, ring.bottom - 1))
                  ('fence', x, y)
                else if (at != null)
                  (at, x, y),
        ]);
    for (final gap in [null, 'fence_gate', 'fence']) {
      final s = fenced(gap);
      final seen = follow(
          s,
          (t) => ResidentRules.position(s, 'ilda', t, night: false)!,
          'hueco=$gap');
      // Never jumps out of a closed fence.
      final out = seen.where((c) => !inside(c));
      final crossed = out.contains((door.$1, ring.bottom - 1));
      if (gap == 'fence') {
        expect(crossed, isFalse);
      } else {
        expect(crossed, isTrue, reason: 'hueco=$gap');
      }
    }
  });

  test('los pescadores no cruzan la valla que corta la orilla', () {
    const s = TownState();
    final b = s.builds.firstWhere((b) => b.id == 'l0').copyWith(helper: 2);
    final shore = TownRules.shoreTiles(b);
    final sign = TownPlan.signOf(s, b), chest = TownRules.chestOf(s, b);
    final clear = [
      for (final p in shore)
        if (p != sign && p != chest) p
    ];
    for (final cuts in [
      [clear[2]],
      [clear[1], clear[clear.length ~/ 2]],
    ]) {
      final f = s.copyWith(decor: [for (final (x, y) in cuts) ('fence', x, y)]);
      final (ox, oy) = f.origin;
      final blocked = TownNpcRules.solids(f);
      expect(TownRules.fisherSpots(f, b), isNotEmpty);
      for (var i = 0; i < 2; i++) {
        for (var t = 0.0; t < 900; t += 0.1) {
          final p = TownRules.helperPos(f, b, i, t);
          final c = ((p.x / 16).floor() - ox, (p.y / 16).floor() - oy);
          expect(blocked, isNot(contains(c)), reason: '$cuts $i a los $t s');
        }
      }
    }
  });
}
