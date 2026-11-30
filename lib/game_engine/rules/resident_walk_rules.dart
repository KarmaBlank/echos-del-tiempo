import 'dart:math' as math;

import '../data/town_layout.dart' show TownSpot;
import '../models/game_map.dart' show Tile;
import '../models/world_save.dart';
import 'sky_rules.dart';
import 'town_access.dart';
import 'town_npc_rules.dart';
import 'town_plan.dart';
import 'town_rules.dart';

/// Daytime walks of the residents with a house (overworld_biomes.md
/// § 10.1). Everything comes from the room clock and the town, so every
/// client sees the same with no network traffic.
///
/// Each resident has its own cycle: it leaves its door, walks to a place
/// of the town over walkable tiles only, stays a while and walks back.
/// Every cycle starts and ends at the door, so it never jumps.
abstract final class ResidentWalkRules {
  static const double _tile = 16;

  /// Seconds per tile walked.
  static const double stepSec = 0.7;

  /// Longest way out, in tiles.
  static const int maxSteps = 22;

  /// Longest way around the fountain of those without a house, in tiles.
  static const int plazaSteps = 7;

  /// Shortest and longest cycle (s): each resident has its own in between.
  static const double minCycle = 44, maxCycle = 68;

  static int hash(String id, int k) {
    var h = 0x811c9dc5;
    for (final c in id.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0x7fffffff;
    }
    h = ((h ^ (k & 0x7fffffff)) * 0x01000193) & 0x7fffffff;
    h ^= h >> 13;
    h = (h * 0x5bd1e995) & 0x7fffffff;
    return h ^ (h >> 15);
  }

  /// A number in [0, 1) of [id] and [k].
  static double unit(String id, int k) => (hash(id, k) & 0xffff) / 0x10000;

  /// Length (s) of the cycle of [npc].
  static double cycle(String npc) =>
      minCycle + (maxCycle - minCycle) * unit(npc, -1);

  static final _walks = Expando<_TownWalk>('residentWalks');
  static final _byKey = <String, _TownWalk>{};

  static _TownWalk _of(TownState s) {
    final hit = _walks[s];
    if (hit != null) return hit;
    final key = TownNpcRules.keyOf(s);
    if (_byKey.length > 8) _byKey.clear();
    return _walks[s] = _byKey[key] ??= _TownWalk({
      ...TownAccess.reach(s)
    }
      ..removeAll(TownNpcRules.solids(s))
      ..removeAll(s.lights)
      ..removeAll([
        for (final b in s.builds)
          if (!b.kind.house) TownRules.chestOf(s, b),
      ]), (c) {
      final p = TownPlan.of(s);
      return Tile.isWalkable(p.at(c.$1 + p.ox, c.$2 + p.oy)) &&
          !TownNpcRules.solids(s).contains(c);
    });
  }

  /// Where [npc], who lives in [home], is at [time] during the day (px).
  static (double, double) position(
      TownState s, String npc, TownRect home, double time) {
    final w = _of(s);
    final door = TownPlan.doorOf(home);
    // Home by nightfall, and out of the door at sunrise.
    return _along(s, w.from(door, home), npc, time, _dayRoom(s));
  }

  /// Where [npc], without a house, is at [time], day and night (px): short
  /// walks around the fountain, each one from its own tile.
  static (double, double) plaza(TownState s, String npc, double time) {
    final f = TownPlan.landmarkOf(s, TownSpot.fountain);
    final r = TownRect(f.x, f.y, f.w, f.h);
    final w = _of(s);
    final near = [
      for (var y = r.y - 2; y < r.bottom + 2; y++)
        for (var x = r.x - 2; x < r.right + 2; x++)
          if (w.tiles.contains((x, y))) (x, y),
    ];
    final start = near.isNotEmpty
        ? near[hash(npc, -3) % near.length]
        : w.nearest(r.x + r.w / 2, r.bottom + 0.5) ?? (r.x, r.bottom);
    return _along(
        s, w.around(start, plazaSteps), npc, time, double.infinity);
  }

  /// Out at night (px): slowly back and forth in front of [at], at most
  /// 12 px to each side and never off the walkable tiles. If that place
  /// is covered, on the nearest free tile.
  static (double, double) nightSpot(
      TownState s, String npc, (double, double) at, double time) {
    final (cx, cy) = at;
    final (ox, oy) = s.origin;
    final w = _of(s);
    final c = w.nearest(cx / _tile - ox, cy / _tile - oy);
    if (c == null) return at;
    final mx = (c.$1 + ox + 0.5) * _tile, my = (c.$2 + oy + 0.5) * _tile;
    final mid = (cx - mx).abs() <= _tile / 2 ? cx : mx;
    final lo = w.tiles.contains((c.$1 - 1, c.$2))
        ? mid - 12
        : math.max(mid - 12, mx);
    final hi = w.tiles.contains((c.$1 + 1, c.$2))
        ? mid + 12
        : math.min(mid + 12, mx);
    final k = (time / 8 + unit(npc, -3) * 2) % 2;
    return (lo + (hi - lo) * (k < 1 ? k : 2 - k), my);
  }

  /// Walks out and back along [tree], at most [room] seconds from its
  /// start.
  static (double, double) _along(
      TownState s, _WalkTree tree, String npc, double time, double room) {
    final (ox, oy) = s.origin;
    (double, double) px((int, int) c) =>
        ((c.$1 + ox + 0.5) * _tile, (c.$2 + oy + 0.5) * _tile);
    if (tree.far.isEmpty) return px(tree.start);

    final len = cycle(npc);
    final t = (time.isFinite ? math.max(0.0, time) : 0.0) +
        unit(npc, -2) * len * 8;
    final k = (t / len).floor();
    final at = t - k * len;
    final path = tree.pathTo(tree.far[hash(npc, k) % tree.far.length]);
    final way = (path.length - 1) * stepSec;
    // Split what is left between waiting at the door and at the place.
    final free = len - way * 2;
    final wait = free * (0.15 + 0.35 * unit(npc, k + 5003));
    final stay = free * (0.2 + 0.25 * unit(npc, k + 9001));
    var d = at < wait
        ? 0.0
        : at < wait + way
            ? at - wait
            : at < wait + way + stay
                ? way
                : math.max(0.0, wait + way * 2 + stay - at);
    d = math.min(d, room);
    final f = (d / stepSec).clamp(0.0, (path.length - 1).toDouble());
    final i = math.min(f.floor(), path.length - 2);
    final (ax, ay) = px(path[i]);
    final (bx, by) = px(path[i + 1]);
    return (ax + (bx - ax) * (f - i), ay + (by - ay) * (f - i));
  }

  /// Seconds of walk from the door allowed now: it grows from sunrise and
  /// runs out at nightfall, when they go inside.
  static double _dayRoom(TownState s) {
    final sky = s.sky;
    if (!sky.started) return double.infinity;
    return math.max(0.0, math.min(sky.clock, SkyRules.daySec - sky.clock));
  }
}

/// The walkable tiles of a town and, per door, the ways from it.
class _TownWalk {
  _TownWalk(this.tiles, this.free);
  final Set<(int, int)> tiles;

  /// Nothing stands there, even if one can't walk to it.
  final bool Function((int, int)) free;
  final _trees = <TownRect, _WalkTree>{};
  final _around = <((int, int), int), _WalkTree>{};
  final _near = <(double, double), (int, int)?>{};

  /// The walkable tile whose centre is nearest to ([x], [y]) (tiles).
  (int, int)? nearest(double x, double y) => _near.putIfAbsent((x, y), () {
        (int, int)? best;
        var bd = double.infinity;
        for (final c in tiles) {
          final dx = c.$1 + 0.5 - x, dy = c.$2 + 0.5 - y;
          final d = dx * dx + dy * dy;
          if (d < bd) (best, bd) = (c, d);
        }
        return best;
      });

  /// The ways of up to [steps] tiles from [start].
  _WalkTree around((int, int) start, int steps) =>
      _around[(start, steps)] ??= _grow(start, steps, 3);

  _WalkTree from((int, int) door, TownRect home) =>
      _trees[home] ??= _build(door, home);

  _WalkTree _build((int, int) door, TownRect home) {
    var start = door;
    if (!tiles.contains(door)) {
      // The door is covered: the nearest free tile around the house.
      (int, int)? best, shut;
      var bd = 1 << 30, sd = 1 << 30;
      final ring = home.inflate(1);
      for (var y = ring.y; y < ring.bottom; y++) {
        for (var x = ring.x; x < ring.right; x++) {
          final d = (x - door.$1).abs() + (y - door.$2).abs();
          if (d < bd && tiles.contains((x, y))) (best, bd) = ((x, y), d);
          if (d < sd && !home.contains(x, y) && free((x, y))) {
            (shut, sd) = ((x, y), d);
          }
        }
      }
      // Closed in: it stays next to its house.
      if (best == null) return _WalkTree(shut ?? door, const {}, const []);
      start = best;
    }
    return _grow(start, ResidentWalkRules.maxSteps, 6);
  }

  _WalkTree _grow((int, int) start, int most, int least) {
    final parent = <(int, int), (int, int)>{};
    final steps = {start: 0};
    final queue = [start];
    for (var i = 0; i < queue.length; i++) {
      final c = queue[i];
      final n = steps[c]!;
      if (n >= most) continue;
      final (x, y) = c;
      for (final o in [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]) {
        if (!tiles.contains(o) || steps.containsKey(o)) continue;
        steps[o] = n + 1;
        parent[o] = c;
        queue.add(o);
      }
    }
    // Real walks, unless it is a tiny corner.
    final long = [for (final c in queue) if (steps[c]! >= least) c];
    return _WalkTree(start, parent,
        long.isNotEmpty ? long : [for (final c in queue) if (c != start) c]);
  }
}

class _WalkTree {
  const _WalkTree(this.start, this.parent, this.far);
  final (int, int) start;
  final Map<(int, int), (int, int)> parent;

  /// Where a walk can go.
  final List<(int, int)> far;

  List<(int, int)> pathTo((int, int) to) {
    final out = [to];
    for (var c = parent[to]; c != null; c = parent[c]) {
      out.add(c);
    }
    return out.reversed.toList();
  }
}
