import '../data/path_catalog.dart';
import '../data/cozy_catalog.dart';
import '../data/tuning_catalog.dart';
import '../models/game_map.dart' show Tile;
import '../models/player_profile.dart';
import '../models/world_save.dart';
import 'autotile.dart';
import 'renown_rules.dart';
import 'town_plan.dart';
import 'town_rules.dart';

/// Why a path material can't be painted now (town_editor.md § 4.6), in
/// the order they are checked: town level, gold, ore.
enum PathLockKind { level, gold, ore }

/// A lock with the numbers its tooltip shows; [item] is the ore id.
typedef PathLock = ({PathLockKind kind, int need, int have, String? item});

/// What one tile of a material costs.
typedef PathCost = ({int gold, int ore, String? item, int level});

/// Town paths drawn by hand (town_editor.md § 4.6). Pure; the numbers in
/// `kTuning[TuningId.town]`. The host runs [paint] / [erase] for every
/// `TownOp.paintPath` / `erasePath`.
abstract final class PathRules {
  static TuningDef get t => tuning(TuningId.town);

  static PathCost cost(TownPathDef d) => (
        gold: t.i('${d.key}Gold'),
        ore: d.ore == null ? 0 : t.i('${d.key}Ore'),
        item: d.ore,
        level: t.i('${d.key}Level'),
      );

  /// Town level (1 = the first `townTiers` step, renown_town_growth.md
  /// § 5.1).
  static int townLevel(TownState s) => RenownRules.townTier(s).index + 1;

  /// Why [p] can't paint [d] in [s] (`null` = unlocked and affordable).
  static PathLock? lock(PlayerProfile p, TownState s, TownPathDef d) {
    final c = cost(d);
    final lv = townLevel(s);
    if (lv < c.level) {
      return (kind: PathLockKind.level, need: c.level, have: lv, item: null);
    }
    if (p.credits < c.gold) {
      return (kind: PathLockKind.gold, need: c.gold, have: p.credits, item: null);
    }
    if (c.item case final item? when c.ore > 0) {
      final have = p.life.ore(item);
      if (have < c.ore) {
        return (kind: PathLockKind.ore, need: c.ore, have: have, item: item);
      }
    }
    return null;
  }

  /// The best material [s] has unlocked by level (ignores the purse):
  /// the CAMINOS tool starts on it.
  static TownPathDef bestUnlocked(TownState s) {
    final lv = townLevel(s);
    return kTownPaths.lastWhere((d) => cost(d).level <= lv,
        orElse: () => kTownPaths.first);
  }

  /// Why no path can go on base-town tile ([x], [y]) (`null` = ok): inside
  /// the town (not the tree border), on bare grass or path, never over
  /// anything else (town_editor.md § 4.6): a place, a building (plots and
  /// water are buildings), its sign or chest, a lighthouse or a
  /// decoration.
  static String? tileError(TownState s, int x, int y) {
    final w = TownPlan.widthOf(s), h = TownPlan.heightOf(s);
    final (ox, oy) = s.origin;
    if ((x + ox < 2 || y + oy < 2 || x + ox >= w - 2 || y + oy >= h - 2) &&
        !TownPlan.exitOf(s).contains(x, y)) {
      return 'Fuera del pueblo';
    }
    if (_covered(s).contains((x, y))) return 'Ahí ya hay algo';
    final tile = TownPlan.of(s).at(x + ox, y + oy);
    if (tile != Tile.grass && tile != Tile.path) return 'Ahí no entra';
    return null;
  }

  /// Base-town tiles taken by something a path can't go under: places,
  /// building parts, signs and chests, lighthouses and decorations.
  static Set<(int, int)> _covered(TownState s) {
    final out = <(int, int)>{};
    void rect(int x0, int y0, int w, int h) {
      for (var y = y0; y < y0 + h; y++) {
        for (var x = x0; x < x0 + w; x++) {
          out.add((x, y));
        }
      }
    }

    for (final l in TownPlan.landmarksOf(s)) {
      rect(l.x, l.y, l.w, l.h);
    }
    for (final b in s.builds) {
      for (final p in b.parts) {
        rect(p.x, p.y, p.w, p.h);
      }
      out.add(TownPlan.signOf(s, b));
      if (b.kind != BuildKind.casa) out.add(TownRules.chestOf(s, b));
    }
    // Lighthouses and light decorations stand over paths (§ 4.6).
    for (final d in s.decor) {
      if (kFarmDecos[d.$1]?.light == null) out.add((d.$2, d.$3));
    }
    return out;
  }

  /// [s] without the hand-drawn path tiles that something now covers
  /// (a building placed or moved over them, old saves), and those tiles
  /// with their material: the host refunds them (town_editor.md § 4.6).
  static (TownState, List<((int, int), String)>) dropCovered(TownState s) {
    if (s.paths.isEmpty) return (s, const []);
    final cov = _covered(s);
    final gone = [
      for (final e in s.paths.entries)
        if (cov.contains(e.key)) (e.key, e.value),
    ];
    if (gone.isEmpty) return (s, const []);
    return (
      s.copyWith(paths: {
        for (final e in s.paths.entries)
          if (!cov.contains(e.key)) e.key: e.value,
      }),
      gone,
    );
  }

  /// [p] with the cost of [gone] path tiles paid back (gold and ore).
  static PlayerProfile refund(
      PlayerProfile p, List<((int, int), String)> gone) {
    var gold = 0;
    final ores = {...p.life.ores};
    for (final (_, id) in gone) {
      final d = townPath(id);
      if (d == null) continue;
      final c = cost(d);
      gold += c.gold;
      if (c.item case final item? when c.ore > 0) {
        ores[item] = (ores[item] ?? 0) + c.ore;
      }
    }
    return p.copyWith(
        credits: p.credits + gold, life: p.life.copyWith(ores: ores));
  }

  /// Paint [id] on map tile ([mx], [my]) paying one tile; `null` if it
  /// can't (locked, bad tile, or that material is already there).
  static (PlayerProfile, TownState)? paint(
      PlayerProfile p, TownState s, String id, int mx, int my) {
    final d = townPath(id);
    if (d == null || lock(p, s, d) != null) return null;
    final (ox, oy) = s.origin;
    final at = (mx - ox, my - oy);
    if (s.paths[at] == id || tileError(s, at.$1, at.$2) != null) return null;
    final c = cost(d);
    var next = p.copyWith(credits: p.credits - c.gold);
    if (c.item case final item? when c.ore > 0) {
      next = next.copyWith(
          life: next.life.copyWith(
              ores: {...next.life.ores, item: next.life.ore(item) - c.ore}));
    }
    return (next, s.copyWith(paths: {...s.paths, at: id}));
  }

  /// Why there is nothing to erase on map tile ([mx], [my]) (`null` =
  /// there is a path).
  static String? eraseError(TownState s, int mx, int my) {
    final (ox, oy) = s.origin;
    return s.paths.containsKey((mx - ox, my - oy))
        ? null
        : 'Ahí no hay camino';
  }

  /// Erase the hand-drawn path on map tile ([mx], [my]) (no refund, like
  /// decorations); `null` if there is none.
  static TownState? erase(TownState s, int mx, int my) {
    if (eraseError(s, mx, my) != null) return null;
    final (ox, oy) = s.origin;
    return s.copyWith(
        paths: {...s.paths}..remove((mx - ox, my - oy)));
  }

  /// Autotile mask of the path on map tile ([x], [y]) of [plan]: its
  /// N / E / S / W neighbours that are path of the same material.
  static int mask(TownPlan plan, int x, int y) {
    final m = plan.materialAt(x, y);
    if (m == null) return 0;
    return Autotile.mask4((dx, dy) => plan.materialAt(x + dx, y + dy) == m);
  }
}
