import 'dart:math' as math;
import 'dart:typed_data';

import '../data/mine_catalog.dart';
import '../data/tuning_catalog.dart';
import '../models/game_map.dart';
import 'battle_engine.dart' show RandomSource;
import 'helper_motion.dart';
import 'mining_rules.dart';

/// What happens in a mine level while time passes (docs/specs/
/// mining_smithing.md § 1.5, § 1.7, § 1.8): veins growing back out of
/// sight, hired miners and their cart. Pure; the host calls it.
abstract final class MineWorkRules {
  static TuningDef get t => MiningRules.t;

  // ---------------- veins growing back (§ 1.5) ----------------

  /// A tile is out of sight when it is outside every viewer's screen
  /// (`regrowSafeTiles` across, 60 % of that up and down) and outside
  /// the light of every torch a viewer may have on screen.
  static bool unseen(int x, int y, List<(double, double)> viewers,
      Iterable<(int, int)> torches) {
    final safe = math.max(1, t.i('regrowSafeTiles'));
    for (final (vx, vy) in viewers) {
      if ((x - vx).abs() < safe && (y - vy).abs() < safe * 0.6) return false;
    }
    // A lit tile nobody can have on screen is as hidden as a dark one:
    // miners light every tunnel they dig.
    if (!viewers.any((v) =>
        (x - v.$1).abs() <= kViewAcross && (y - v.$2).abs() <= kViewDown)) {
      return true;
    }
    const lit = kTorchReach * kTorchReach;
    for (final (tx, ty) in torches) {
      final dx = x - tx, dy = y - ty;
      if (dx * dx + dy * dy <= lit) return false;
    }
    return true;
  }

  /// Farthest a tile on screen can be from its player (tiles): the whole
  /// view, with the camera against the edge of the map.
  static const kViewAcross = 30, kViewDown = 18;

  /// Tiles a torch keeps lit (radius of the torch light, rounded up).
  static const kTorchReach = 7;

  /// [st] with the due veins grown back into intact rock near where they
  /// were, never in sight of [viewers] (tile coordinates). A vein whose
  /// rock around is all in sight waits; with no rock left around, it
  /// looks farther and farther.
  static MineLevelState regrowTick(MineLevel lvl, MineLevelState st,
      double now, List<(double, double)> viewers, RandomSource rand) {
    if (st.regrow.isEmpty) return st;
    final due = [
      for (final e in st.regrow.entries)
        if (e.value <= now) e.key
    ]..sort();
    if (due.isEmpty) return st;
    final torches = [for (final i in st.torches) lvl.xy(i)];
    final rad = math.max(1, t.i('regrowRadius'));
    var grown = st.grown, regrow = st.regrow;
    for (final i in due) {
      final (ox, oy) = lvl.xy(i);
      final code = MineTile.veins.contains(lvl.rows[oy][ox])
          ? lvl.rows[oy][ox]
          : (st.grown[i] ?? Tile.ore);
      final cands = <(int, int)>[];
      final most = math.max(lvl.width, lvl.height);
      for (var r = rad, rock = false; !rock; r *= 2) {
        for (var y = math.max(1, oy - r);
            y <= math.min(lvl.height - 2, oy + r);
            y++) {
          for (var x = math.max(1, ox - r);
              x <= math.min(lvl.width - 2, ox + r);
              x++) {
            final j = lvl.idx(x, y);
            if (st.dug.contains(j) || grown.containsKey(j)) continue;
            if (st.torches.contains(j)) continue;
            if (lvl.rows[y][x] != Tile.wall) continue;
            rock = true;
            if (unseen(x, y, viewers, torches)) cands.add((x, y));
          }
        }
        if (r >= most) break;
      }
      if (cands.isEmpty) continue;
      final (gx, gy) = cands[(rand() * cands.length).floor() % cands.length];
      grown = {...grown, lvl.idx(gx, gy): code};
      regrow = {...regrow}..remove(i);
    }
    if (identical(regrow, st.regrow)) return st;
    return st.copyWith(grown: grown, regrow: regrow);
  }

  // ---------------- discovered veins (§ 1.11) ----------------

  /// [st] with the veins [who] discovers standing at tile ([px], [py]):
  /// veins within `discoverLit` tiles (their glow is plain to see) and
  /// veins showing on a tunnel face (next to walkable ground) within
  /// `discoverView` tiles. [detect]: the Pico sub-path B radius (tiles)
  /// inside which hidden veins are sensed through the rock.
  static MineLevelState discover(
      MineLevel lvl, MineLevelState st, String who, double px, double py,
      {double detect = 0}) {
    final lit = math.max(t.d('discoverLit'), detect),
        view = math.max(t.d('discoverView'), detect);
    final r = view.ceil();
    final cx = px.floor(), cy = py.floor();
    final had = st.knownBy(who);
    Set<int>? add;
    for (var y = math.max(0, cy - r); y <= math.min(lvl.height - 1, cy + r); y++) {
      for (var x = math.max(0, cx - r); x <= math.min(lvl.width - 1, cx + r); x++) {
        final i = lvl.idx(x, y);
        if (had.contains(i)) continue;
        if (!MineTile.veins.contains(MiningRules.tileAt(lvl, st, x, y))) {
          continue;
        }
        final d2 = (x + 0.5 - px) * (x + 0.5 - px) + (y + 0.5 - py) * (y + 0.5 - py);
        if (d2 > view * view) continue;
        var seen = d2 <= lit * lit;
        if (!seen) {
          for (final (dx, dy) in _n4) {
            if (Tile.isWalkable(MiningRules.tileAt(lvl, st, x + dx, y + dy))) {
              seen = true;
              break;
            }
          }
        }
        if (seen) (add ??= {}).add(i);
      }
    }
    if (add == null) return st;
    return st.copyWith(known: {...st.known, who: {...had, ...add}});
  }

  /// Hidden veins within [radius] tiles of ([px], [py]): vein tiles with
  /// no walkable neighbour (still inside the rock). The Pico sub-path B
  /// perk (`detect`, life_trees_v2.md § 5) makes them sparkle; the gem
  /// ring of a sealed grotto counts, so hidden grottoes sparkle too.
  static List<(int, int)> hiddenVeins(
      MineLevel lvl, MineLevelState st, double px, double py, double radius) {
    if (radius <= 0) return const [];
    final r = radius.ceil(), cx = px.floor(), cy = py.floor();
    final out = <(int, int)>[];
    for (var y = math.max(0, cy - r); y <= math.min(lvl.height - 1, cy + r); y++) {
      for (var x = math.max(0, cx - r); x <= math.min(lvl.width - 1, cx + r); x++) {
        if (!MineTile.veins.contains(MiningRules.tileAt(lvl, st, x, y))) {
          continue;
        }
        final dx = x + 0.5 - px, dy = y + 0.5 - py;
        if (dx * dx + dy * dy > radius * radius) continue;
        var open = false;
        for (final (ax, ay) in _n4) {
          if (Tile.isWalkable(MiningRules.tileAt(lvl, st, x + ax, y + ay))) {
            open = true;
            break;
          }
        }
        if (!open) out.add((x, y));
      }
    }
    return out;
  }

  /// The veins [who] has on the minimap now: discovered and still veins.
  static List<(int, int, String)> knownVeins(
      MineLevel lvl, MineLevelState st, String who) => [
        for (final i in st.knownBy(who))
          if (lvl.xy(i) case (final x, final y)
              when MineTile.veins.contains(MiningRules.tileAt(lvl, st, x, y)))
            (x, y, MiningRules.tileAt(lvl, st, x, y))
      ];

  // ---------------- miners (§ 1.7) ----------------

  /// Where a new miner starts: next to the station.
  /// Next to the station, on the nearest walkable tile no other miner of
  /// [st] stands on (two helpers never share a tile).
  static (int, int) minerSpawn(MineLevel lvl, [MineLevelState? st]) {
    final base = (lvl.station.$1 - 1, lvl.station.$2 + 1);
    if (st == null || st.miners.isEmpty) return base;
    final taken = {for (final m in st.miners) lvl.idx(m.x, m.y)};
    return _freeNear(lvl, st, base.$1, base.$2, taken) ?? base;
  }

  /// The nearest walkable tile to ([x], [y]) (breadth-first, walking
  /// only) whose index is not in [taken]; `null` if none.
  static (int, int)? _freeNear(
      MineLevel lvl, MineLevelState st, int x, int y, Set<int> taken) {
    final seen = <int>{lvl.idx(x, y)};
    final q = <(int, int)>[(x, y)];
    for (var k = 0; k < q.length && k < 4096; k++) {
      final (cx, cy) = q[k];
      if (!taken.contains(lvl.idx(cx, cy)) &&
          Tile.isWalkable(MiningRules.tileAt(lvl, st, cx, cy))) {
        return (cx, cy);
      }
      for (final (dx, dy) in _n4) {
        final nx = cx + dx, ny = cy + dy;
        if (nx < 0 || ny < 0 || nx >= lvl.width || ny >= lvl.height) continue;
        if (!seen.add(lvl.idx(nx, ny))) continue;
        if (k > 0 && !Tile.isWalkable(MiningRules.tileAt(lvl, st, cx, cy))) {
          continue;
        }
        q.add((nx, ny));
      }
    }
    return null;
  }

  /// Where miner [m] is drawn at room second [time], in tiles (fractional
  /// while walking), and whether it is swinging its pick. Same walk/work
  /// curve as every helper (`HelperMotion`), over one [stepSec].
  static ({double x, double y, bool work}) minerPos(
      MinerState m, double time) {
    final step = stepSec(m.tier);
    final f = ((time - m.at) / step).clamp(0.0, 1.0);
    final moved = m.fx != m.x || m.fy != m.y;
    final p = HelperMotion.walkThenWork((m.fx, m.fy), (m.x, m.y), f);
    return (x: p.x, y: p.y, work: moved ? p.work : m.work > 0);
  }

  static const _n4 = [(1, 0), (-1, 0), (0, 1), (0, -1)];

  /// Cost of entering a tile for a miner (`null` = never): walking 1,
  /// breaking rock or a vein 4 + hits.
  static int? _cost(
      MineLevel lvl, MineLevelState st, int x, int y, int tier) {
    final c = MiningRules.tileAt(lvl, st, x, y);
    if (Tile.isWalkable(c)) return 1;
    if (!MineTile.breakable.contains(c)) return null;
    // Rock or a vein its pick cannot break: it routes around (§ 1.7).
    if (c != MineTile.wallTorch && MiningRules.reqTierOf(c, lvl.level) > tier) {
      return null;
    }
    return 4 + MiningRules.hits(c, lvl.level);
  }

  /// Gold and ingots to raise a miner's pick to [tier] (`null` = no
  /// such tier).
  static ({int gold, String ingot, int n})? upgradeCost(int tier) {
    final tool = mineTool(kMineTools
        .firstWhere((d) => d.tier == tier, orElse: () => kMineTools.first)
        .id);
    if (tier < 1 || tier > kMineTools.last.tier || tool?.ingot == null) {
      return null;
    }
    return (
      gold: t.i('minerUpGold') * tier,
      ingot: tool!.ingot!,
      n: t.i('minerUpIngots') * tier,
    );
  }

  /// Pick tier, gold and ingots of a miner hired on mine [level]: it
  /// comes with the pick that level needs, for the same price as hiring
  /// it with the first one and raising it tier by tier (§ 1.7).
  static ({int tier, int gold, Map<String, int> ingots}) hireCost(int level) {
    final tier = MiningRules.reqTier(level).clamp(0, kMineTools.last.tier);
    var gold = t.i('minerCost');
    final ingots = <String, int>{};
    for (var i = 1; i <= tier; i++) {
      final c = upgradeCost(i);
      if (c == null) continue;
      gold += c.gold;
      ingots[c.ingot] = (ingots[c.ingot] ?? 0) + c.n;
    }
    return (tier: tier, gold: gold, ingots: ingots);
  }

  /// What a miner gets from [code]: the vein's yield scaled down by
  /// `minerYield` (always less than a player on average; no tool bonus,
  /// no oil). Rounded at random so a single drop (gems, rares) still
  /// comes [k] of the time instead of never.
  static Map<String, int> minerYield(
      RandomSource rand, String biome, String code) {
    final got = MiningRules.veinYield(rand, biome, code: code);
    final k = t.d('minerYield');
    final out = <String, int>{};
    for (final e in got.entries) {
      final n = (e.value * k + rand()).floor().clamp(0, e.value);
      if (n > 0) out[e.key] = n;
    }
    return out;
  }

  /// The first step of the cheapest route from ([x], [y]) to the nearest
  /// vein (Dijkstra over walking and digging; a vein entered is mined).
  /// `null` when no vein is left.
  static (int, int)? nextStep(
          MineLevel lvl, MineLevelState st, int x, int y, {int tier = 0}) =>
      route(lvl, st, x, y, tier: tier)?.step;

  /// [nextStep] plus the vein it heads to. Veins in [claimed] (tile
  /// indexes) are skipped and tiles in [blocked] are never entered: the
  /// reservations of the other miners (host-authoritative, § 1.7).
  /// [grid]: the costs already read for [tier], to share them.
  /// With [goal] it heads to the nearest tile that meets it instead.
  static ({(int, int) step, int target})? route(
      MineLevel lvl, MineLevelState st, int x, int y,
      {int tier = 0,
      Set<int> claimed = const {},
      Set<int> blocked = const {},
      bool Function(int x, int y)? goal,
      MineGrid? grid}) {
    final g = grid ?? MineGrid(lvl, st, tier);
    final w = lvl.width, h = lvl.height;
    final dist = Int32List(w * h)..fillRange(0, w * h, 1 << 30);
    final from = Int32List(w * h);
    final start = lvl.idx(x, y);
    dist[start] = 0;
    // Costs are small integers: one bucket per distance, no sorting.
    final buckets = <List<int>>[
      [start]
    ];
    for (var d = 0; d < buckets.length; d++) {
      final b = buckets[d];
      for (var n = 0; n < b.length; n++) {
        final i = b[n];
        if (dist[i] != d) continue;
        final cx = i % w, cy = i ~/ w;
        if (i != start &&
            (goal != null
                ? goal(cx, cy)
                : g.vein[i] == 1 && !claimed.contains(i))) {
          var k = i;
          while (from[k] != start) {
            k = from[k];
          }
          return (step: lvl.xy(k), target: i);
        }
        for (final (dx, dy) in _n4) {
          final nx = cx + dx, ny = cy + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
          final j = ny * w + nx;
          final c = g.cost[j];
          if (c == 0) continue;
          final nd = d + c;
          if (nd >= dist[j] || blocked.contains(j)) continue;
          dist[j] = nd;
          from[j] = i;
          while (buckets.length <= nd) {
            buckets.add([]);
          }
          buckets[nd].add(j);
        }
      }
    }
    return null;
  }

  static final _status = Expando<Map<int, MinerStatus>>('minerStatus');

  /// What each miner of [st] is up to, by id (§ 1.7), read from the
  /// shared state: the miners before it reserve their veins first, like
  /// in [minerStep]. Worked out once per state (it never changes).
  static Map<int, MinerStatus> statuses(MineLevel lvl, MineLevelState st) {
    final cached = _status[st];
    if (cached != null) return cached;
    final out = <int, MinerStatus>{};
    final claimed = <int>{};
    final grids = <int, MineGrid>{};
    final cap = math.max(1, t.i('minerBag'));
    for (final m in st.miners) {
      final r = m.bagTotal >= cap
          ? null
          : route(lvl, st, m.x, m.y,
              tier: m.tier,
              claimed: claimed,
              grid: grids[m.tier] ??= MineGrid(lvl, st, m.tier));
      if (r != null) claimed.add(r.target);
      out[m.id] = r != null
          ? MinerStatus.working
          : m.bag.isEmpty
              ? MinerStatus.noVeins
              : switch (st.cart.phase) {
                  CartPhase.mine => MinerStatus.unloading,
                  CartPhase.town => MinerStatus.cartInTown,
                  _ => MinerStatus.cartAway,
                };
    }
    return _status[st] = out;
  }

  static final _veinTiers = Expando<Set<int>>('veinTiers');

  /// The pick tiers the veins left on this level need.
  static Set<int> veinTiers(MineLevel lvl, MineLevelState st) =>
      _veinTiers[st] ??= {
        for (var y = 0; y < lvl.height; y++)
          for (var x = 0; x < lvl.width; x++)
            if (MiningRules.tileAt(lvl, st, x, y) case final c
                when MineTile.veins.contains(c))
              MiningRules.reqTierOf(c, lvl.level)
      };

  /// The lowest better pick that would give [m], with no vein left for
  /// its own at [place], more to mine here or on another level of this
  /// mine with a station (§ 1.7). `null` if no better pick helps.
  static int? pickNeeded(
      MinesState mines, String place, MinerState m, String? worldId) {
    int? best;
    for (final e in mines.entries) {
      if (!e.value.station || !sameMine(e.key, place)) continue;
      final lvl = MiningRules.level(e.key, worldId: worldId);
      if (lvl == null) continue;
      for (final need in veinTiers(lvl, e.value)) {
        if (need > m.tier && (best == null || need < best)) best = need;
      }
    }
    return best;
  }

  /// Seconds one step (a tile walked or a blow) takes a miner with pick
  /// [tier]: each tier makes it `minerTierSpeed` faster (§ 1.7).
  static double stepSec(int tier) => math.max(
      tickSec,
      t.d('minerStepSec') /
          (1 + math.max(0.0, t.d('minerTierSpeed')) * math.max(0, tier)));

  /// How often the host checks whose step is over.
  static const tickSec = 0.1;

  /// Whether [m] ended its step at [now] ([m.at] later than [now]: the
  /// clock started again with the world).
  static bool due(MinerState m, double now) =>
      m.at > now || now - m.at >= stepSec(m.tier) - 1e-6;

  /// The tile [m] is digging (its next step), for the swing of its pick;
  /// `null` if it is not digging.
  static (int, int)? digTarget(MineLevel lvl, MineLevelState st, MinerState m) {
    if (m.work <= 0) return null;
    // All at once and once per state, in the order they reserve veins.
    return (_targets[st] ??= () {
      final out = <int, (int, int)?>{};
      final claimed = <int>{};
      final grids = <int, MineGrid>{};
      for (final o in st.miners) {
        final r = route(lvl, st, o.x, o.y,
            tier: o.tier,
            claimed: claimed,
            grid: grids[o.tier] ??= MineGrid(lvl, st, o.tier));
        if (r != null) claimed.add(r.target);
        out[o.id] = r?.step;
      }
      return out;
    }())[m.id];
  }

  static final _targets = Expando<Map<int, (int, int)?>>('digTargets');

  /// A miner empties its bag within this many tiles of the station.
  static const kMinerDropTiles = 3;

  static bool _atStation(MineLevel lvl, int x, int y) =>
      (x - lvl.station.$1).abs() + (y - lvl.station.$2).abs() <=
      kMinerDropTiles;

  static Map<String, int> _sum(Map<String, int> a, Map<String, int> b) => {
        ...a,
        for (final e in b.entries) e.key: (a[e.key] ?? 0) + e.value,
      };

  /// One work step of every miner of [st] that is [due]: walk,
  /// dig toward the nearest vein into its bag, carry a full bag to this
  /// level's cart and light the tunnel every `minerTorchEvery` tiles.
  /// Miners in [resting] (by id) stand still; [onDone] gets the id of
  /// each one with nothing left to mine here and an empty bag.
  static MineLevelState minerStep(
      MineLevel lvl, MineLevelState st, double now, RandomSource rand,
      {Set<int> resting = const {}, void Function(int id)? onDone}) {
    if (!st.station || !st.miners.any((m) => due(m, now))) return st;
    var cur = st;
    final cap = math.max(1, t.i('minerBag'));
    // Reservations (§ 1.7): veins already targeted and tiles already
    // taken (stood on or being entered) by the miners before this one.
    final claimed = <int>{};
    final taken = <int>{};
    final all = [...st.miners];
    // Costs per pick tier, read once per step and kept up to date.
    final grids = <int, MineGrid>{};
    MineGrid gridOf(int tier) =>
        grids[tier] ??= MineGrid(lvl, cur, tier);
    // Later miners that already moved this step (they swapped tiles).
    final moved = <int>{};
    for (var n = 0; n < all.length; n++) {
      if (moved.contains(n)) continue;
      // Still walking or swinging: it keeps its tiles and its vein.
      if (!due(all[n], now)) {
        final o = all[n];
        taken
          ..add(lvl.idx(o.x, o.y))
          ..add(lvl.idx(o.fx, o.fy));
        if (o.bagTotal < cap && !resting.contains(o.id)) {
          final r = route(lvl, cur, o.x, o.y,
              tier: o.tier, claimed: claimed, grid: gridOf(o.tier));
          if (r != null) claimed.add(r.target);
        }
        continue;
      }
      // Settle the last step: from now on it stands on its tile.
      var m = all[n].copyWith(fx: all[n].x, fy: all[n].y, at: now);
      final here = lvl.idx(m.x, m.y);
      // Tiles of the miners still to move this step, plus those taken.
      final blocked = {
        ...taken,
        for (var k = n + 1; k < all.length; k++) lvl.idx(all[k].x, all[k].y),
      };
      void stay(MinerState v) {
        all[n] = v;
        taken.add(lvl.idx(v.x, v.y));
      }

      // Standing where an earlier miner already is (stacked hires, old
      // saves): this step it only steps aside to a free tile.
      if (taken.contains(here)) {
        final free = _freeNear(lvl, cur, m.x, m.y, blocked);
        if (free != null) m = m.copyWith(x: free.$1, y: free.$2, work: 0);
        stay(m);
        continue;
      }
      if (m.id > 0 && resting.contains(m.id)) {
        stay(m.copyWith(work: 0));
        continue;
      }
      final full = m.bagTotal >= cap;
      var r = full
          ? null
          : route(lvl, cur, m.x, m.y,
                  tier: m.tier,
                  claimed: claimed,
                  blocked: blocked,
                  grid: gridOf(m.tier)) ??
              // Only another miner is in the way: it may swap with it.
              (blocked.isEmpty
                  ? null
                  : route(lvl, cur, m.x, m.y,
                      tier: m.tier, claimed: claimed, grid: gridOf(m.tier)));
      final toCart = r == null;
      if (r != null) {
        claimed.add(r.target);
      } else if (_atStation(lvl, m.x, m.y)) {
        if (m.bag.isEmpty) {
          onDone?.call(m.id);
        } else if (cur.cart.phase == CartPhase.mine) {
          var cart = cur.cart.copyWith(load: _sum(cur.cart.load, m.bag));
          if (cart.total >= math.max(1, t.i('cartCap'))) {
            cart = cart.copyWith(phase: CartPhase.toTown, t: now);
          }
          cur = cur.copyWith(cart: cart);
          m = m.copyWith(bag: const {});
        }
        stay(m.copyWith(work: 0));
        continue;
      } else {
        r = route(lvl, cur, m.x, m.y,
            tier: m.tier,
            goal: (x, y) => _atStation(lvl, x, y),
            grid: gridOf(m.tier));
        if (r == null) {
          if (m.bag.isEmpty) onDone?.call(m.id);
          stay(m.copyWith(work: 0));
          continue;
        }
      }
      final (sx, sy) = r.step;
      final to = lvl.idx(sx, sy);
      if (blocked.contains(to)) {
        // Face to face in a tunnel: trade tiles with a miner that is
        // neither digging nor already moved. Queuing for a cart that is
        // away just waits.
        final k = toCart && cur.cart.phase != CartPhase.mine
            ? -1
            : all.indexWhere((o) => lvl.idx(o.x, o.y) == to);
        if (k >= 0 &&
            k != n &&
            all[k].work == 0 &&
            !moved.contains(k) &&
            (due(all[k], now) ||
                (all[k].fx == all[k].x && all[k].fy == all[k].y)) &&
            (k > n || (all[k].fx == all[k].x && all[k].fy == all[k].y))) {
          all[k] = all[k].copyWith(x: m.x, y: m.y, fx: sx, fy: sy, at: now);
          moved.add(k);
          taken.add(here);
          stay(m.copyWith(x: sx, y: sy, work: 0));
        } else {
          stay(m.copyWith(work: 0));
        }
        continue;
      }
      taken.add(to);
      final code = MiningRules.tileAt(lvl, cur, sx, sy);
      if (Tile.isWalkable(code)) {
        m = m.copyWith(x: sx, y: sy, work: 0);
      } else {
        // Digging from its own tile: that tile stays taken too.
        taken.add(here);
        final work = m.work + math.max(1, t.i('minerPower')).toInt();
        if (work < MiningRules.hits(code, lvl.level)) {
          m = m.copyWith(work: work);
        } else {
          cur = MiningRules.dig(lvl, cur, sx, sy, now);
          for (final g in grids.values) {
            g.read(cur, sx, sy);
          }
          if (MineTile.veins.contains(code) || code == MineTile.crystal) {
            m = m.copyWith(bag: _sum(m.bag, minerYield(rand, lvl.biome, code)));
          }
          var since = m.sinceTorch + 1;
          if (since >= math.max(1, t.i('minerTorchEvery')) &&
              !cur.torches.contains(here)) {
            cur = cur.copyWith(torches: {...cur.torches, here});
            since = 0;
          }
          m = m.copyWith(
              x: sx,
              y: sy,
              work: 0,
              sinceTorch: since,
              stat: m.stat.copyWith(xp: (m.stat.xp + 1).round()));
        }
      }
      all[n] = m;
    }
    return cur.copyWith(miners: all);
  }

  // ---------------- crews: the miners of a whole world (§ 1.7) ----------

  /// How many miners [who] has in the mine of [place], all its levels
  /// (the limit is per mine, § 1.7).
  static int owned(MinesState mines, String place, String who) => [
        for (final e in mines.entries)
          if (sameMine(e.key, place))
            for (final m in e.value.miners)
              if (m.owner == who) m
      ].length;

  /// The place of miner [id] and its index there, or `null`.
  static (String, int)? find(MinesState mines, int id) {
    if (id <= 0) return null;
    for (final e in mines.entries) {
      final k = e.value.miners.indexWhere((m) => m.id == id);
      if (k >= 0) return (e.key, k);
    }
    return null;
  }

  /// The next free miner id.
  static int nextId(MinesState mines) =>
      1 +
      mines.values
          .expand((s) => s.miners)
          .fold(0, (a, m) => math.max(a, m.id));

  /// [mines] with an id on every miner (old saves have none).
  static MinesState withIds(MinesState mines) {
    if (!mines.values.any((s) => s.miners.any((m) => m.id <= 0))) return mines;
    var next = nextId(mines);
    return {
      for (final k in (mines.keys.toList()..sort()))
        k: mines[k]!.copyWith(miners: [
          for (final m in mines[k]!.miners)
            m.id > 0 ? m : m.copyWith(id: next++)
        ]),
    };
  }

  /// Both places are levels of one mine.
  static bool sameMine(String a, String b) {
    final pa = MiningRules.parse(a), pb = MiningRules.parse(b);
    return pa != null && pb != null && pa.$1 == pb.$1 && pa.$2 == pb.$2;
  }

  /// What [who] sees in the miners panel at [place]: this level's miners
  /// (same order), the rest of this mine's, then their own elsewhere.
  static List<(String, MinerState)> crew(
      MinesState mines, String place, String who) {
    final keys = mines.keys.toList()..sort();
    return [
      for (final m in mines[place]?.miners ?? const <MinerState>[]) (place, m),
      for (final near in const [true, false])
        for (final k in keys)
          if (k != place && sameMine(k, place) == near)
            for (final m in mines[k]!.miners)
              if (near || m.owner == who) (k, m),
    ];
  }

  /// The miner [who] would dismiss standing at [place]: their last one
  /// here, else in this mine; else one of this mine that is nobody's.
  /// Never one of another mine. `null` if none.
  static (String, MinerState)? toFire(
      MinesState mines, String place, String who) {
    final list = crew(mines, place, who);
    for (final ok in <bool Function((String, MinerState))>[
      (e) => e.$2.owner == who && e.$1 == place,
      (e) => e.$2.owner == who && sameMine(e.$1, place),
      (e) => e.$2.owner.isEmpty && e.$1 == place,
      (e) => e.$2.owner.isEmpty,
    ]) {
      final hit = list.where(ok);
      if (hit.isNotEmpty) return hit.last;
    }
    return null;
  }

  /// [mines] without miner [id]; its bag goes to its level's cart.
  static MinesState fire(MinesState mines, int id) {
    final at = find(mines, id);
    if (at == null) return mines;
    final st = mines[at.$1]!;
    return {
      ...mines,
      at.$1: st.copyWith(
        miners: [...st.miners]..removeAt(at.$2),
        cart: st.cart
            .copyWith(load: _sum(st.cart.load, st.miners[at.$2].bag)),
      ),
    };
  }

  /// Miner [id], done at [place], goes to the next level of its mine
  /// with a station and a vein for it: the levels below first, then from
  /// the top. `null` = no level has work.
  static MinesState? moveOn(
      MinesState mines, String place, int id, double now, String? worldId) {
    final p = MiningRules.parse(place);
    final at = find(mines, id);
    if (p == null || at == null || at.$1 != place) return null;
    final m = mines[place]!.miners[at.$2];
    for (final l in [
      for (var i = p.$3 + 1; i < MiningRules.levels; i++) i,
      for (var i = 0; i < p.$3; i++) i,
    ]) {
      final to = MiningRules.placeOf(p.$1, p.$2, l);
      final st = mines[to];
      if (st == null || !st.station) continue;
      final lvl = MiningRules.level(to, worldId: worldId);
      if (lvl == null) continue;
      final (x, y) = minerSpawn(lvl, st);
      // A vein its own miners are not already after: else it would
      // bounce between levels.
      final claimed = <int>{};
      for (final o in st.miners) {
        final r = route(lvl, st, o.x, o.y, tier: o.tier, claimed: claimed);
        if (r != null) claimed.add(r.target);
      }
      if (route(lvl, st, x, y, tier: m.tier, claimed: claimed) == null) {
        continue;
      }
      return {
        ...mines,
        place: mines[place]!.copyWith(
            miners: [...mines[place]!.miners]..removeAt(at.$2)),
        to: st.copyWith(miners: [
          ...st.miners,
          m.copyWith(
              x: x, y: y, fx: x, fy: y, at: now, work: 0, sinceTorch: 0),
        ]),
      };
    }
    return null;
  }

  /// One work step of every miner of the world. [rest]: miner id → room
  /// second until which it rests because no level had work (host only,
  /// updated here).
  static MinesState crewStep(MinesState mines, double now, RandomSource rand,
      {String? worldId, required Map<int, double> rest}) {
    var out = withIds(mines);
    // A world loaded again restarts its clock: no rest outlives that.
    final pause = t.d('minerRestSec');
    rest.removeWhere((_, until) => until <= now || until > now + pause);
    final resting = rest.keys.toSet();
    final done = <(String, int)>[];
    for (final place in out.keys.toList()..sort()) {
      final st = out[place]!;
      if (!st.station || st.miners.isEmpty) continue;
      final lvl = MiningRules.level(place, worldId: worldId);
      if (lvl == null) continue;
      final next = minerStep(lvl, st, now, rand,
          resting: resting, onDone: (id) => done.add((place, id)));
      out = {...out, place: next};
    }
    // After every level stepped, so nobody steps twice.
    for (final (place, id) in done) {
      final next = moveOn(out, place, id, now, worldId);
      if (next == null) {
        rest[id] = now + pause;
      } else {
        out = next;
      }
    }
    return out;
  }

  // ---------------- carts (§ 1.8) ----------------

  /// [c] after the time passes: a cart rolling to town parks there after
  /// `cartTravelSec`; one rolling back is at its mine `cartBackSec` after
  /// being unloaded.
  static MineCart cartTick(MineCart c, double now) {
    switch (c.phase) {
      case CartPhase.toTown:
        final at = c.t + t.d('cartTravelSec');
        return now >= at ? c.copyWith(phase: CartPhase.town, t: at) : c;
      case CartPhase.back:
        final at = c.t + t.d('cartBackSec');
        return now >= at
            ? MineCart(phase: CartPhase.mine, t: at, load: c.load)
            : c;
      case CartPhase.mine || CartPhase.town:
        return c;
    }
  }

  /// Seconds until a cart rolling to town arrives (0 when parked).
  static double arriveIn(MineCart c, double now) => c.phase == CartPhase.toTown
      ? math.max(0, c.t + t.d('cartTravelSec') - now)
      : 0;

  /// The carts parked or arriving in town, by mine level place, oldest
  /// first.
  static List<(String, MineCart)> townCarts(MinesState mines) => [
        for (final k in (mines.keys.toList()..sort()))
          if (mines[k]!.cart.phase != CartPhase.mine) (k, mines[k]!.cart)
      ]..sort((a, b) => a.$2.t.compareTo(b.$2.t));

  /// Taking by hand what the cart of [st] has while it is still in the
  /// mine: it stays there, empty. `null` if it is away or empty.
  static (MineLevelState, Map<String, int>)? collect(MineLevelState st) {
    final c = st.cart;
    if (c.phase != CartPhase.mine || c.total <= 0) return null;
    return (st.copyWith(cart: c.copyWith(load: const {})), c.load);
  }

  /// Unloading: the cart of [st] (parked in town) rolls back empty. Its
  /// load is returned.
  static (MineLevelState, Map<String, int>)? unload(
      MineLevelState st, double now) {
    if (st.cart.phase != CartPhase.town) return null;
    return (
      st.copyWith(cart: MineCart(phase: CartPhase.back, t: now)),
      st.cart.load,
    );
  }
}

/// What entering each tile of a level costs a miner of one pick tier
/// (0 = never) and which tiles are veins (§ 1.7).
class MineGrid {
  MineGrid(this.lvl, MineLevelState st, this.tier)
      : cost = Uint16List(lvl.width * lvl.height),
        vein = Uint8List(lvl.width * lvl.height) {
    for (var y = 0; y < lvl.height; y++) {
      for (var x = 0; x < lvl.width; x++) {
        read(st, x, y);
      }
    }
  }

  final MineLevel lvl;
  final int tier;
  final Uint16List cost;
  final Uint8List vein;

  /// Reads tile ([x], [y]) again.
  void read(MineLevelState st, int x, int y) {
    final i = lvl.idx(x, y);
    cost[i] = MineWorkRules._cost(lvl, st, x, y, tier) ?? 0;
    vein[i] =
        MineTile.veins.contains(MiningRules.tileAt(lvl, st, x, y)) ? 1 : 0;
  }
}

/// What a miner is up to (mining_smithing.md § 1.7).
enum MinerStatus { working, unloading, cartAway, cartInTown, noVeins }
