import '../models/game_map.dart' show Tile;
import '../models/world_save.dart';
import 'animal_rules.dart';
import 'cozy_rules.dart';
import 'map_generator.dart';
import 'renown_rules.dart';
import 'town_access.dart';
import 'town_dressing_rules.dart';
import 'town_plan.dart';
import 'town_rules.dart';

/// The pieces the town gets as it grows (renown_town_growth.md § 5.2):
/// the host adds them to `TownState.decor` once per tier; from there on
/// they are decorations like any other. Pure.
abstract final class TownPropsRules {
  static const _sides = [(1, 0), (-1, 0), (0, 1), (0, -1)];

  /// Tiles where a solid town piece never goes: the plaza, the exit, the
  /// old lanes, every door front and what is next to a sign, a chest,
  /// the water or any possible corral gate.
  static Set<(int, int)> keepClear(TownState s) {
    final out = {...TownPlan.doorClearance(s)};
    void rect(TownRect r) {
      for (var y = r.y; y < r.bottom; y++) {
        for (var x = r.x; x < r.right; x++) {
          out.add((x, y));
        }
      }
    }

    void around((int, int) p) {
      out.add(p);
      for (final (dx, dy) in _sides) {
        out.add((p.$1 + dx, p.$2 + dy));
      }
    }

    TownPlan.plaza(s).forEach(rect);
    TownPlan.lanes(s).forEach(rect);
    final plan = TownPlan.of(s);
    final (ox, oy) = s.origin;
    for (var y = 0; y < plan.height; y++) {
      for (var x = 0; x < plan.width; x++) {
        final t = plan.tiles[y][x];
        if (t == Tile.water || t == Tile.fishing) around((x - ox, y - oy));
      }
    }
    for (final b in s.builds) {
      around(TownPlan.signOf(s, b));
      if (b.kind.house) {
        around(TownPlan.doorOf(b.bounds));
      } else {
        around(TownRules.chestOf(s, b));
      }
      if (b.kind.ranch) {
        for (final (_, o) in AnimalRules.gateSpots(b)) {
          out.add(o);
        }
      }
    }
    return out;
  }

  /// A solid piece on [at] leaves everything else reachable and every
  /// gate where it is. [s]: the town without that piece.
  static bool keepsWay(TownState s, String id, (int, int) at) {
    final next = s.copyWith(decor: [...s.decor, (id, at.$1, at.$2)]);
    final before = TownAccess.reach(s)..remove(at);
    if (!TownAccess.reach(next).containsAll(before)) return false;
    final a = TownAccess.gates(s), b = TownAccess.gates(next);
    return a.keys.every((k) => a[k] == b[k]);
  }

  /// Adds what the town still misses for its tier. The same object if
  /// there is nothing to add.
  static TownState settle(TownState s) {
    final tier = RenownRules.townTier(s).index;
    if (tier <= s.dressed) return s;
    final was = TownDressingRules.tierDressing(s.dressed);
    final now = TownDressingRules.tierDressing(tier);
    final (ox, oy) = s.origin;
    final old = TownDressingRules.layout(
        MapGenerator.town(s), TownDressingRules.of(tier, null),
        ox: ox, oy: oy);
    (int, int) base((int, int) p) => (p.$1 - ox, p.$2 - oy);
    final clear = keepClear(s);
    var out = s;

    bool put(String id, (int, int) at) {
      if (clear.contains(at) ||
          CozyRules.decorError(out, at.$1, at.$2, id: id) != null ||
          !keepsWay(out, id, at)) {
        return false;
      }
      out = out.copyWith(decor: [...out.decor, (id, at.$1, at.$2)]);
      return true;
    }

    /// Up to [n] of [id]: each at its usual spot or the nearest that fits.
    void some(String id, int n, Iterable<(int, int)> spots) {
      for (final p in spots.map(base).take(n)) {
        final near = [
          for (var dy = -5; dy <= 5; dy++)
            for (var dx = -5; dx <= 5; dx++) (p.$1 + dx, p.$2 + dy),
        ];
        int d((int, int) a) =>
            (a.$1 - p.$1) * (a.$1 - p.$1) + (a.$2 - p.$2) * (a.$2 - p.$2);
        near.sort((a, b) {
          final by = d(a).compareTo(d(b));
          if (by != 0) return by;
          return a.$2 != b.$2 ? a.$2 - b.$2 : a.$1 - b.$1;
        });
        for (final c in near) {
          if (put(id, c)) break;
        }
      }
    }

    if (now.well && !was.well) some('town_well', 1, [if (old.well case final p?) p]);
    if (now.noticeBoard && !was.noticeBoard) {
      some('town_board', 1, [if (old.board case final p?) p]);
    }
    some('town_banner', now.banners - was.banners,
        old.banners.skip(was.banners));
    some('town_lamp', now.lampPosts - was.lampPosts,
        old.lamps.skip(was.lampPosts));
    if (now.fences && !was.fences) {
      // Short runs with two open tiles between them.
      for (final p in old.fences.map(base)) {
        final flat = p.$2 == 0 || p.$2 == 13;
        if ((flat ? p.$1 : p.$2) % 6 < 4) put('fence', p);
      }
      // A lone post does not look like a fence.
      final added = {
        for (final d in out.decor)
          if (d.$1 == 'fence' && !s.decor.contains(d)) (d.$2, d.$3),
      };
      final cells = CozyRules.fenceCells(out);
      out = out.copyWith(decor: [
        for (final d in out.decor)
          if (!added.contains((d.$2, d.$3)) ||
              _sides.any((o) => cells.contains((d.$2 + o.$1, d.$3 + o.$2))))
            d,
      ]);
    }
    return out.copyWith(dressed: tier);
  }
}
