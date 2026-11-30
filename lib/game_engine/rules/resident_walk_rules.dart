import 'dart:math' as math;

import '../models/world_save.dart';
import 'sky_rules.dart';
import 'town_access.dart';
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
    final key = '${TownPlan.keyOf(s)}|'
        '${s.decor.map((d) => '${d.$1}${d.$2}.${d.$3}').join(',')}|'
        '${s.lights.join()}';
    if (_byKey.length > 8) _byKey.clear();
    return _walks[s] = _byKey[key] ??= _TownWalk({
      ...TownAccess.reach(s)
    }
      ..removeAll(s.lights)
      ..removeAll([
        for (final b in s.builds)
          if (!b.kind.house) TownRules.chestOf(s, b),
      ]));
  }

  /// Where [npc], who lives in [home], is at [time] during the day (px).
  static (double, double) position(
      TownState s, String npc, TownRect home, double time) {
    final w = _of(s);
    final door = TownPlan.doorOf(home);
    final tree = w.from(door, home);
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
    // Home by nightfall, and out of the door at sunrise.
    d = math.min(d, _dayRoom(s));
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
  _TownWalk(this.tiles);
  final Set<(int, int)> tiles;
  final _trees = <TownRect, _WalkTree>{};

  _WalkTree from((int, int) door, TownRect home) =>
      _trees[home] ??= _build(door, home);

  _WalkTree _build((int, int) door, TownRect home) {
    var start = door;
    if (!tiles.contains(door)) {
      // The door is covered: the nearest free tile around the house.
      (int, int)? best;
      var bd = 1 << 30;
      final ring = home.inflate(1);
      for (var y = ring.y; y < ring.bottom; y++) {
        for (var x = ring.x; x < ring.right; x++) {
          final d = (x - door.$1).abs() + (y - door.$2).abs();
          if (d < bd && tiles.contains((x, y))) (best, bd) = ((x, y), d);
        }
      }
      if (best == null) return _WalkTree(door, const {}, const []);
      start = best;
    }
    final parent = <(int, int), (int, int)>{};
    final steps = {start: 0};
    final queue = [start];
    for (var i = 0; i < queue.length; i++) {
      final c = queue[i];
      final n = steps[c]!;
      if (n >= ResidentWalkRules.maxSteps) continue;
      final (x, y) = c;
      for (final o in [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]) {
        if (!tiles.contains(o) || steps.containsKey(o)) continue;
        steps[o] = n + 1;
        parent[o] = c;
        queue.add(o);
      }
    }
    // Real walks, unless the house is in a tiny corner.
    final long = [for (final c in queue) if (steps[c]! >= 6) c];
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
