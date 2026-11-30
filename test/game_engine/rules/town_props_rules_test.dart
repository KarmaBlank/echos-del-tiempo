import 'package:echos_del_tiempo/game_engine/data/animals_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/cozy_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/town_layout.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:echos_del_tiempo/game_engine/models/renown.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/cozy_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/map_generator.dart';
import 'package:echos_del_tiempo/game_engine/rules/renown_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_access.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_npc_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_plan.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_props_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import '../session_test_helpers.dart';

/// Pieces of a grown town (renown_town_growth.md § 5.2) and cleared loose
/// trees (cozy_life.md § 3.2).
void main() {
  TownState renowned(TownState s, int tier) {
    for (var n = 0; n < 4000; n++) {
      final t = s.copyWith(renown: RenownState(rifts: n));
      if (RenownRules.townTier(t).index >= tier) return t;
    }
    final t = s.copyWith(
        renown: RenownState(
            zones: {for (var i = 0; i < 12; i++) i},
            rifts: 999,
            lore: 999,
            tourneys: 999));
    expect(RenownRules.townTier(t).index, greaterThanOrEqualTo(tier));
    return t;
  }

  TownState ranch() {
    for (var y = 2; y < 14; y++) {
      for (var x = 2; x < 28; x++) {
        final r =
            TownRules.place(const TownState(), kAnimalHomes.values.first.id, x, y);
        if (r.town != null) return r.town!;
      }
    }
    fail('no room for a coop');
  }

  List<(String, int, int)> added(TownState a, TownState b) => [
        for (final d in b.decor)
          if (!a.decor.contains(d)) d,
      ];

  final towns = <String, TownState>{
    'default': const TownState(),
    'expanded': const TownState(
        sides: {TownSide.norte: 1, TownSide.oeste: 1}),
    'ranch': ranch(),
    'decorated': TownState(decor: [
      for (var x = 4; x < 28; x += 2)
        for (final y in [0, 5, 13, 18]) ('pot', x, y),
    ]),
  };

  for (final MapEntry(key: name, value: town) in towns.entries) {
    test('$name: nothing covered, closed or moved', () {
      for (var tier = 1; tier <= 3; tier++) {
        final s = renowned(town, tier);
        final out = TownPropsRules.settle(s);
        final (ox, oy) = s.origin;
        final plan = TownPlan.of(s);
        final clear = TownPropsRules.keepClear(s);
        expect(out.decor.take(s.decor.length), s.decor);
        final fresh = added(s, out);
        expect(fresh, isNotEmpty);
        final at = {for (final d in fresh) (d.$2, d.$3)};
        expect(at.length, fresh.length);
        for (final d in fresh) {
          final p = (d.$2, d.$3);
          expect(plan.at(p.$1 + ox, p.$2 + oy), Tile.grass, reason: '$d');
          for (final (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
            expect(plan.at(p.$1 + ox + dx, p.$2 + oy + dy),
                isNot(anyOf(Tile.water, Tile.fishing)),
                reason: '$d');
          }
          expect(clear, isNot(contains(p)), reason: '$d');
          expect(s.decor.any((o) => (o.$2, o.$3) == p), isFalse);
        }
        expect(TownAccess.reach(out),
            containsAll(TownAccess.reach(s).difference(at)));
        expect(TownAccess.gates(out), TownAccess.gates(s));
        // Solid for players and villagers alike.
        final map = MapGenerator.town(out);
        for (final (x, y) in at) {
          expect(map.blocked, contains((x + ox, y + oy)));
        }
        expect(TownNpcRules.solids(out), containsAll(at));
      }
    });
  }

  test('each tier adds only what is new; what was erased stays out', () {
    var s = TownPropsRules.settle(renowned(const TownState(), 1));
    int count(String id) => s.decor.where((d) => d.$1 == id).length;
    expect((count('town_lamp'), count('town_well')), (2, 0));
    expect(count('fence'), greaterThan(3));
    expect(identical(TownPropsRules.settle(s), s), isTrue);
    final lamp = s.decor.firstWhere((d) => d.$1 == 'town_lamp');
    s = CozyRules.removeDecor(s, TownState.decorId(lamp.$2, lamp.$3))!;
    s = TownState.fromJson(s.toJson());
    expect(identical(TownPropsRules.settle(s), s), isTrue);
    final fences = count('fence');
    s = TownPropsRules.settle(renowned(s, 2));
    expect((count('town_lamp'), count('town_well'), count('town_board')),
        (3, 1, 1));
    expect(count('fence'), fences);
  });

  test('they move to a free spot, never onto the plaza, and are not sold',
      () {
    final s = TownPropsRules.settle(renowned(const TownState(), 2));
    final w = s.decor.firstWhere((d) => d.$1 == 'town_well');
    final id = TownState.decorId(w.$2, w.$3);
    final plaza = TownPlan.plaza(s).first;
    expect(CozyRules.moveDecor(s, id, plaza.x, plaza.y), isNull);
    TownState? moved;
    for (var x = 13; x < 28 && moved == null; x++) {
      moved = CozyRules.moveDecor(s, id, x, 18);
    }
    expect(moved!.decor, isNot(contains(w)));
    final p = newProfile('Ana', 'guerrero').copyWith(credits: 9999);
    for (final d in kFarmDecos.values.where((d) => d.town)) {
      for (var x = 3; x < 28; x++) {
        expect(CozyRules.placeDecor(p, s, d.id, x, 18), isNull);
      }
    }
  });

  test('the host adds them, waits for the edit and frees who was there', () {
    final e = sessionEngine();
    final first = e.addPlayer(e.create(), 'p0', newProfile('Ana', 'guerrero'))!;
    final grown = renowned(first.state.town, 2);
    final well = TownPropsRules.settle(grown)
        .decor
        .firstWhere((d) => d.$1 == 'town_well');
    var s = first.state.copy()
      ..town = grown
      ..townEditor = 'p0';
    final (ox, oy) = grown.origin;
    s.players['p0']!
      ..x = (well.$2 + ox) * 16 + 8
      ..y = (well.$3 + oy) * 16 + 8;
    s = e.tick(s, 0.05).state;
    expect(s.town.dressed, 0);
    s = e.tick(s.copy()..townEditor = null, 0.05).state;
    expect(s.town.dressed, 2);
    final p = s.players['p0']!;
    expect(((p.x / 16).floor() - ox, (p.y / 16).floor() - oy),
        isNot((well.$2, well.$3)));
  });

  group('loose trees', () {
    (int, int) tree(TownState s) => TownLayout.trees
        .firstWhere((t) => TownRules.looseTreeAt(
                s, t.$1 + s.origin.$1, t.$2 + s.origin.$2) !=
            null);

    test('erased by the editor only, saved and with no seed', () {
      final e = sessionEngine();
      var s = e.addPlayer(e.create(), 'p0', newProfile('Ana', 'guerrero'))!
          .state;
      s = e.addPlayer(s, 'p1', newProfile('Beto', 'maga'))!.state;
      final at = tree(s.town);
      final act0 = TownAction(TownOp.remove, target: TownState.treeId(at));
      expect(e.apply(s, 'p1', act0), isNull);
      s = act(e, s, 'p0', const TownAction(TownOp.lock));
      expect(e.apply(s, 'p1', act0), isNull);
      final seeds = s.players['p0']!.profile.life.farm.toJson();
      s = act(e, s, 'p0', act0);
      expect(s.players['p0']!.profile.life.farm.toJson(), seeds);
      expect(e.apply(s, 'p0', act0), isNull);
      final back = TownState.fromJson(s.town.toJson());
      expect(back.cleared, {at});
      final (ox, oy) = back.origin;
      expect(MapGenerator.town(back).tileAt(at.$1 + ox, at.$2 + oy),
          Tile.grass);
      // The border stays.
      expect(TownRules.looseTreeAt(back, 0, 5), isNull);
      expect(TownRules.clearTree(back, 'tree@0,0'), isNull);
    });

    test('nothing else moves, in any town', () {
      for (final MapEntry(key: name, value: s) in towns.entries) {
        final out = s.copyWith(cleared: TownLayout.trees.toSet());
        List<Object> spots(TownState t) => [
              for (final l in TownPlan.landmarksOf(t)) (l.id, l.x, l.y, l.w),
              for (final b in t.builds) ...[
                TownPlan.signOf(t, b),
                TownRules.chestOf(t, b),
              ],
            ];
        expect(spots(out), spots(s), reason: name);
        expect(TownAccess.gates(out), TownAccess.gates(s), reason: name);
        final a = TownPlan.of(s), b = TownPlan.of(out);
        final (ox, oy) = s.origin;
        for (var y = 0; y < a.height; y++) {
          for (var x = 0; x < a.width; x++) {
            if (a.at(x, y) == b.at(x, y)) continue;
            expect(TownLayout.trees, contains((x - ox, y - oy)));
          }
        }
      }
    });
  });
}
