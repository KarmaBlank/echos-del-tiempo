import '../data/town_layout.dart';
import '../models/world_save.dart';
import 'town_access.dart';
import 'town_plan.dart';
import 'town_rules.dart';

/// Where the 4 × 3 town cart station stands (mining_smithing.md § 1.8).
/// Pure. Its position has its own mark, so nothing else in a saved town
/// moves because of it; nothing is ever removed to make room.
abstract final class CartStationRules {
  /// Mark with the corner of the 4 × 3 station.
  static const yardMark = '@cart_yard';

  /// Mark with the corner of the old 2 × 1 station, kept while the town
  /// has no room for the new one.
  static const smallMark = '@cart_small';

  /// Whether [s] already says where its station is.
  static bool settled(TownState s) =>
      s.marks.containsKey(yardMark) || s.marks.containsKey(smallMark);

  /// The station of [s]. [old] are the places of the town with the old
  /// 2 × 1 station where it was.
  static TownLandmark station(TownState s, List<TownLandmark> old) {
    final yard = TownLayout.landmark(TownSpot.carts);
    if (s.marks[yardMark] case (final x, final y)) return yard.at(x, y);
    const small = TownLayout.oldCarts;
    if (s.marks[smallMark] case (final x, final y)) return small.at(x, y);
    final was = old.firstWhere((l) => l.spot == TownSpot.carts);
    final at = _find(s, old, was);
    return at == null ? was : yard.at(at.$1, at.$2);
  }

  /// [s] with the place of its station written down, so it never moves by
  /// itself. A small one gets another try at the full size.
  static TownState settle(TownState s) {
    if (s.marks.containsKey(yardMark)) return s;
    final open = s.copyWith(marks: {...s.marks}..remove(smallMark));
    final l = TownPlan.landmarkOf(open, TownSpot.carts);
    final full = l.h > 1;
    // Still no room: it stays right where it was.
    if (!full && s.marks.containsKey(smallMark)) return s;
    return open.copyWith(
        marks: {...open.marks, full ? yardMark : smallMark: (l.x, l.y)});
  }

  /// Why the station can't stand at its place in [next] (or `null`): it
  /// would cover a lighthouse, a decoration, a sign or a chest.
  static String? covers(TownState next) {
    final l = TownPlan.landmarkOf(next, TownSpot.carts);
    final r = TownRect(l.x, l.y, l.w, l.h);
    final busy = [
      ...next.lights,
      for (final d in next.decor) (d.$2, d.$3),
      for (final b in next.builds) ...[
        TownPlan.signOf(next, b),
        if (!b.kind.house) TownRules.chestOf(next, b),
      ],
    ];
    return busy.any((p) => r.contains(p.$1, p.$2)) ? 'Ahí ya hay algo' : null;
  }

  /// The free corner nearest to the old station, or `null` if the town
  /// has no room.
  static (int, int)? _find(
      TownState s, List<TownLandmark> old, TownLandmark was) {
    final yard = TownLayout.landmark(TownSpot.carts);
    final others = [
      for (final l in old)
        if (l.spot != TownSpot.carts) l,
    ];
    // Signs and chests as they are today, with the old station there.
    final today = TownPlan.withPlaces(s, old);
    // Without any station: what can be walked to, at most.
    final bare = TownPlan.withPlaces(s, others);
    final walk = TownAccess.reach(bare);
    final (ox, oy) = s.origin;
    final w = TownPlan.widthOf(s), h = TownPlan.heightOf(s);
    final solid = [
      for (final l in others) TownRect(l.x, l.y, l.w, l.h).inflate(1),
      for (final b in s.builds)
        for (final p in b.parts) p.inflate(1),
      ...TownPlan.plaza(bare),
    ];
    final under = {
      ...s.lights,
      ...s.paths.keys,
      for (final d in s.decor) (d.$2, d.$3),
      ...TownLayout.trees,
    };
    // Loose trees and town trees never stay in front of a door.
    final front = {
      ...TownLayout.trees,
      for (final d in s.decor)
        if (TownAccess.solidDecor(d.$1)) (d.$2, d.$3),
    };
    final lanes = TownPlan.lanes(s);
    final around = {
      for (final b in s.builds) ...[
        TownPlan.signOf(today, b),
        if (!b.kind.house) TownRules.chestOf(today, b),
      ],
    };

    // Twice the distance between both centers, to stay whole.
    int far((int, int) c) =>
        (2 * c.$1 + yard.w - 2 * was.x - was.w).abs() +
        (2 * c.$2 + yard.h - 2 * was.y - was.h).abs();
    // Off the busiest ground while there is room elsewhere.
    int busy((int, int) c) =>
        lanes.any((l) => l.overlaps(TownRect(c.$1, c.$2, yard.w, yard.h)))
            ? 1
            : 0;
    final spots = [
      for (var y = 1 - oy; y + yard.h + oy <= h - 2; y++)
        for (var x = 2 - ox; x + yard.w + ox <= w - 2; x++)
          if (_clear(TownRect(x, y, yard.w, yard.h), solid, under, around) &&
              !front.any(TownPlan.frontOf(yard.at(x, y)).contains))
            (x, y),
    ]..sort((a, b) {
        final lane = busy(a).compareTo(busy(b));
        if (lane != 0) return lane;
        final d = far(a).compareTo(far(b));
        if (d != 0) return d;
        final row = a.$2.compareTo(b.$2);
        return row != 0 ? row : a.$1.compareTo(b.$1);
      });
    for (final at in spots) {
      final l = yard.at(at.$1, at.$2);
      final r = TownRect(l.x, l.y, l.w, l.h);
      final door = TownPlan.doorOf(r);
      if (!walk.contains(door)) continue;
      // Whatever could be walked to still can, fences included.
      final left = TownAccess.reach(TownPlan.withPlaces(s, [...others, l]));
      if (left.contains(door) &&
          walk.every((p) => r.contains(p.$1, p.$2) || left.contains(p))) {
        return at;
      }
    }
    return null;
  }

  static bool _clear(TownRect r, List<TownRect> solid, Set<(int, int)> under,
      Set<(int, int)> around) {
    if (solid.any((o) => o.overlaps(r))) return false;
    if (under.any((p) => r.contains(p.$1, p.$2))) return false;
    final ring = r.inflate(1);
    return !around.any((p) => ring.contains(p.$1, p.$2));
  }
}
