import 'package:echos_del_tiempo/game_engine/data/construction_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/path_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart' show Tile;
import 'package:echos_del_tiempo/game_engine/models/life_skills.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/renown.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/autotile.dart';
import 'package:echos_del_tiempo/game_engine/rules/map_generator.dart';
import 'package:echos_del_tiempo/game_engine/rules/path_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/resident_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_access.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_plan.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/cozy_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

// Town paths (town_editor.md § 4.1, § 4.6): only the ones
// players paint, their costs and locks, and the host op.

/// A town whose level is [level] (1 Caserío, 2 Aldea, 3 Pueblo).
TownState _town(int level) => TownState(
    renown: RenownState(lore: switch (level) { 1 => 0, 2 => 12, _ => 30 }));

/// The first spot (scanning rows) where a house fits with its door
/// tile free and away from any path (map coordinates).
TownState _withHouse(TownState t) {
  for (var y = 2; y < 20; y++) {
    for (var x = 4; x < 30; x++) {
      final r = TownRules.place(t, kCasaId, x, y);
      final n = r.town;
      if (n == null) continue;
      final (dx, dy) = TownPlan.doorOf(n.build(r.id!)!.bounds);
      final (ox, oy) = n.origin;
      final before = TownPlan.of(t);
      if (before.at(dx + ox, dy + oy) != Tile.grass) continue;
      return n;
    }
  }
  fail('no spot for a house');
}

/// The first free grass tile (base-town coordinates) for a path.
(int, int) _grass(TownState t) {
  final (ox, oy) = t.origin;
  for (var y = 2; y < 20; y++) {
    for (var x = 3; x < 31; x++) {
      if (TownPlan.of(t).at(x + ox, y + oy) == Tile.grass &&
          PathRules.tileError(t, x, y) == null) {
        return (x, y);
      }
    }
  }
  fail('no grass');
}

/// Every path tile of the town (map coordinates).
Set<(int, int)> _pathsIn(TownState t) {
  final p = TownPlan.of(t);
  return {
    for (var y = 0; y < p.height; y++)
      for (var x = 0; x < p.width; x++)
        if (p.at(x, y) == Tile.path) (x, y),
  };
}

PlayerProfile _rich({int gold = 1000, int bronze = 10}) =>
    PlayerProfile(name: 'Ana', classId: 'guerrero', credits: gold).copyWith(
        life: LifeSkills(ores: {'ore_bronze': bronze, 'ore_copper': 10}));

void main() {
  group('only painted paths', () {
    test('no town lays paths, grown, rearranged, built or moved', () {
      final t = _withHouse(const TownState());
      final house = t.builds.firstWhere((b) => b.kind == BuildKind.casa);
      final (ox, oy) = t.origin;
      TownState? moved;
      for (var dx = 3; dx < 12 && moved == null; dx++) {
        moved = TownRules.move(t, house.id, house.anchor.$1 + ox + dx,
                house.anchor.$2 + oy)
            .town;
      }
      for (final s in [
        const TownState(),
        TownState(sides: {for (final v in TownSide.values) v: 2}),
        t,
        moved!,
        TownState.fromJson(moved.toJson()),
        TownRules.move(const TownState(), '@forge', 26, 8).town!,
        TownRules.move(const TownState(), '@fountain', 28, 9).town!,
      ]) {
        expect(_pathsIn(s), isEmpty);
        expect(TownPlan.of(s).unreached, isEmpty);
      }
    });

    test('painted paths stay as painted when something is built', () {
      final at = _grass(const TownState());
      final t = _withHouse(const TownState().copyWith(paths: {at: 'dirt'}));
      final (ox, oy) = t.origin;
      expect(t.paths, {at: 'dirt'});
      expect(_pathsIn(t).difference({(at.$1 + ox, at.$2 + oy)}), isEmpty);
      expect(_pathsIn(TownState.fromJson(t.toJson())), _pathsIn(t));
    });

    test('painting never moves signs', () {
      const t = TownState();
      final (ox, oy) = t.origin;
      final p = TownPlan.of(t);
      final all = t.copyWith(paths: {
        for (var y = 0; y < p.height; y++)
          for (var x = 0; x < p.width; x++)
            if (PathRules.tileError(t, x - ox, y - oy) == null)
              (x - ox, y - oy): 'dirt',
      });
      for (final b in t.builds) {
        expect(TownPlan.signOf(all, b), TownPlan.signOf(t, b));
      }
      expect(TownPlan.of(all).unreached, isEmpty);
    });

    test('the south exit works with no path and with a painted one', () {
      for (final s in [
        const TownState(),
        const TownState(sides: {TownSide.sur: 1, TownSide.oeste: 1}),
        TownRules.move(const TownState(), '@fountain', 28, 9).town!,
      ]) {
        final (ox, oy) = s.origin;
        final out = TownPlan.exitOf(s);
        final x = out.x + ox, y = out.bottom - 1 + oy;
        for (final v in [
          s,
          s.copyWith(paths: {(out.x, out.bottom - 1): 'dirt'}),
        ]) {
          final m = MapGenerator.townOf(v);
          expect(y, m.height - 1);
          expect(WorldRules.isSolid(m, x, y), isFalse);
          expect(WorldRules.isTravelTile(m, x, y), isTrue);
        }
        expect(PathRules.tileError(s, out.x, out.bottom - 1), isNull);
        expect(
            TownRules.place(s, 'huerta_chica', out.x + ox - 1, y - 4).error,
            isNotNull);
      }
    });

    test('an edit that walls something off is refused, with the reason', () {
      const t = TownState();
      final e = TownPlan.exitOf(t);
      // A field of water right across the way out.
      final shut = t.copyWith(builds: [
        ...t.builds,
        TownBuild(
            'wall',
            BuildKind.lago,
            [TownRect(-5, e.y - 2, 60, 3)]),
      ]);
      expect(TownPlan.of(shut).unreached, contains(TownPlan.exitId));
      expect(TownAccess.cutsOff(t, shut, 'wall'),
          'Así no se puede llegar a algo del pueblo');
      // What an old save already had cut off doesn't block editing.
      expect(TownAccess.cutsOff(shut, shut, 'other'), isNull);
    });

    test('a hand path under a building is hidden, not lost', () {
      const t = TownState();
      final lake = t.builds.firstWhere((b) => b.id == 'l0');
      final (lx, ly) = lake.anchor;
      final s = t.copyWith(paths: {(lx + 1, ly + 1): 'dirt'});
      final (ox, oy) = s.origin;
      expect(TownPlan.of(s).hand.containsKey((lx + 1 + ox, ly + 1 + oy)),
          isFalse);
      expect(s.paths, hasLength(1));
    });
  });

  group('materials, costs and locks', () {
    test('dirt is the default and always unlocked', () {
      expect(kTownPaths.first.id, kDefaultPath);
      expect(PathRules.cost(kTownPaths.first).level, 1);
      expect(PathRules.lock(_rich(), _town(1), kTownPaths.first), isNull);
    });

    test('stone needs town level 2, runic cobble level 3 and ore', () {
      final stone = townPath('stone')!, rune = townPath('rune')!;
      expect(PathRules.townLevel(_town(1)), 1);
      expect(PathRules.townLevel(_town(2)), 2);
      expect(PathRules.townLevel(_town(3)), 3);
      final l = PathRules.lock(_rich(), _town(1), stone)!;
      expect((l.kind, l.need, l.have), (PathLockKind.level, 2, 1));
      expect(PathRules.lock(_rich(), _town(2), stone), isNull);
      expect(PathRules.lock(_rich(), _town(2), rune)!.kind,
          PathLockKind.level);
      expect(PathRules.lock(_rich(), _town(3), rune), isNull);
      final ore = PathRules.lock(_rich(bronze: 0), _town(3), rune)!;
      expect((ore.kind, ore.item, ore.have, ore.need),
          (PathLockKind.ore, 'ore_bronze', 0, 1));
      final gold = PathRules.lock(_rich(gold: 1), _town(3), rune)!;
      expect(gold.kind, PathLockKind.gold);
    });

    test('the CAMINOS tool starts on the best material unlocked', () {
      expect(PathRules.bestUnlocked(_town(1)).id, 'dirt');
      expect(PathRules.bestUnlocked(_town(2)).id, 'stone');
      expect(PathRules.bestUnlocked(_town(3)).id, 'rune');
    });

    test('painting pays per tile; erasing only hand-drawn tiles', () {
      final t = _town(3);
      final (ox, oy) = t.origin;
      final at = _grass(t);
      final c = PathRules.cost(townPath('rune')!);
      final r = PathRules.paint(_rich(), t, 'rune', at.$1 + ox, at.$2 + oy)!;
      expect(r.$1.credits, 1000 - c.gold);
      expect(r.$1.life.ore('ore_bronze'), 10 - c.ore);
      expect(r.$2.paths[at], 'rune');
      // Same material again: nothing to pay.
      expect(PathRules.paint(r.$1, r.$2, 'rune', at.$1 + ox, at.$2 + oy),
          isNull);
      expect(TownPlan.of(r.$2).materialAt(at.$1 + ox, at.$2 + oy), 'rune');
      final e = PathRules.erase(r.$2, at.$1 + ox, at.$2 + oy)!;
      expect(e.paths, isEmpty);
      // Nothing painted: nothing to erase.
      expect(PathRules.eraseError(e, at.$1 + ox, at.$2 + oy), isNotNull);
      // Not on a place nor out of the town.
      final lake = t.builds.first;
      expect(PathRules.tileError(t, lake.anchor.$1, lake.anchor.$2), isNotNull);
      expect(PathRules.tileError(t, -ox, -oy), isNotNull);
    });

    test('pieces autotile per material', () {
      final t = _town(3);
      final (ox, oy) = t.origin;
      final s = t.copyWith(paths: {
        (5, 4): 'stone',
        (6, 4): 'stone',
        (7, 4): 'rune',
      });
      final p = TownPlan.of(s);
      expect(PathRules.mask(p, 6 + ox, 4 + oy), Autotile.w);
      expect(PathRules.mask(p, 7 + ox, 4 + oy), 0);
      // No path: no piece.
      expect(PathRules.mask(p, 6 + ox, 3 + oy), 0);
      expect(townPath('stone')!.sprite(5), 'path_stone_5');
    });

    test('saves: pth round-trips; old stone_path decor becomes stone', () {
      final s = const TownState().copyWith(paths: {(5, 24): 'rune'});
      expect(TownState.fromJson(s.toJson()).paths, {(5, 24): 'rune'});
      final old = TownState.fromJson({
        'dc': [
          ['stone_path', 3, 22],
          ['fence', 4, 22],
        ],
      });
      expect(old.paths, {(3, 22): 'stone'});
      expect(old.decor, [('fence', 4, 22)]);
    });
  });

  group('nothing over anything', () {
    test('painting is refused on buildings, plots, water, decor', () {
      final lake = const TownState().builds.firstWhere((b) => b.id == 'l0');
      final farm = const TownState().builds.firstWhere((b) => b.id == 'h0');
      final at = _grass(const TownState());
      final t = const TownState().copyWith(
          decor: [('pot', at.$1, at.$2)], lights: [(at.$1 + 1, at.$2)]);
      expect(PathRules.tileError(t, lake.anchor.$1 + 1, lake.anchor.$2 + 1),
          isNotNull);
      expect(PathRules.tileError(t, farm.anchor.$1, farm.anchor.$2),
          isNotNull);
      expect(PathRules.tileError(t, at.$1, at.$2), isNotNull);
      // Lights stand over paths (a paved town still lights up).
      expect(PathRules.tileError(t, at.$1 + 1, at.$2), isNull);
      final sign = TownPlan.signOf(t, lake);
      expect(PathRules.tileError(t, sign.$1, sign.$2), isNotNull);
    });

    test('decorations do not go over a drawn path; lights do', () {
      final at = _grass(const TownState());
      final t = const TownState().copyWith(paths: {at: 'dirt'});
      expect(TownRules.lightError(t, at.$1, at.$2), isNull);
      expect(CozyRules.decorError(t, at.$1, at.$2, id: 'lamp'), isNull);
      expect(CozyRules.decorError(t, at.$1, at.$2, id: 'pot'), isNotNull);
      // A lamp on a path does not drop the path.
      final lit = t.copyWith(decor: [('lamp', at.$1, at.$2)]);
      expect(PathRules.dropCovered(lit).$2, isEmpty);
    });

    test('a building over drawn paths removes them and refunds them', () {
      final t = _withHouse(_town(3));
      final house = t.builds.firstWhere((b) => b.kind == BuildKind.casa);
      final (hx, hy) = house.anchor;
      final s = t.copyWith(paths: {
        (hx, hy): 'rune',
        (hx + 1, hy + 1): 'dirt',
        (hx + 10, 4): 'dirt',
      });
      final (out, gone) = PathRules.dropCovered(s);
      expect(gone.map((g) => g.$2).toSet(), {'rune', 'dirt'});
      expect(gone, hasLength(2));
      expect(out.paths.keys, [(hx + 10, 4)]);
      final p = PathRules.refund(_rich(gold: 0, bronze: 0), gone);
      expect(p.credits, PathRules.cost(townPath('rune')!).gold +
          PathRules.cost(townPath('dirt')!).gold);
      expect(p.life.ore('ore_bronze'), 1);
    });

    test('host: placing a house on drawn paths drops and refunds them', () {
      final e = sessionEngine();
      var s = e
          .addPlayer(e.create(), 'p0',
              newProfile('Ana', 'guerrero').copyWith(
                  credits: 5000,
                  life: LifeSkills(crafts: const {'tabla': 20})))!
          .state;
      final built = _withHouse(s.town);
      final house = built.builds.firstWhere((b) => b.kind == BuildKind.casa);
      final (hx, hy) = house.anchor;
      final (ox, oy) = s.town.origin;
      s = act(e, s, 'p0', const TownAction(TownOp.lock));
      s = act(e, s, 'p0',
          TownAction(TownOp.paintPath, id: 'dirt', x: hx + ox + 1, y: hy + oy + 1));
      final gold = s.players['p0']!.profile.credits;
      final r = e.apply(
          s,
          'p0',
          TownAction(TownOp.place, id: kCasaId, x: hx + ox, y: hy + oy));
      expect(r, isNotNull);
      expect(r!.state.town.paths, isEmpty);
      expect(r.state.players['p0']!.profile.credits,
          gold - ResidentRules.placeCost().gold +
              PathRules.cost(townPath('dirt')!).gold);
    });

    test('old saves: paths under buildings are dropped on load', () {
      final lake = const TownState().builds.firstWhere((b) => b.id == 'l0');
      final (lx, ly) = lake.anchor;
      final at = _grass(const TownState());
      final t = TownState.fromJson({
        ...const TownState().toJson(),
        'dc': [
          ['stone_path', lx + 1, ly + 1],
          ['stone_path', at.$1, at.$2],
        ],
        'pth': [
          ['dirt', lx + 2, ly + 2],
        ],
      });
      expect(t.paths, {at: 'stone'});
    });
  });

  test('host: paintPath / erasePath need the lock and the level', () {
    final e = sessionEngine();
    var s = e
        .addPlayer(e.create(), 'p0',
            newProfile('Ana', 'guerrero').copyWith(credits: 500))!
        .state;
    s = e.addPlayer(s, 'p1', newProfile('Beto', 'maga'))!.state;
    final (ox, oy) = s.town.origin;
    final at = _grass(s.town);
    final mx = at.$1 + ox, my = at.$2 + oy;
    s = act(e, s, 'p0', const TownAction(TownOp.lock));
    // Someone else holds the lock: refused.
    expect(
        e.apply(s, 'p1',
            TownAction(TownOp.paintPath, id: 'dirt', x: mx, y: my)),
        isNull);
    // Level 1 town: stone is locked.
    expect(
        e.apply(s, 'p0',
            TownAction(TownOp.paintPath, id: 'stone', x: mx, y: my)),
        isNull);
    s = act(e, s, 'p0', TownAction(TownOp.paintPath, id: 'dirt', x: mx, y: my));
    expect(s.town.paths[at], 'dirt');
    expect(s.players['p0']!.profile.credits,
        500 - PathRules.cost(townPath('dirt')!).gold);
    s = act(e, s, 'p0', TownAction(TownOp.erasePath, x: mx, y: my));
    expect(s.town.paths, isEmpty);
  });
}
