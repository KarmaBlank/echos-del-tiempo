// Trade events (docs/specs/trade_events.md). Pure and deterministic: the
// host rolls with (world seed, day, salt) and applies hits; peers only
// read the resulting TradeEventsState.

import 'dart:math' as math;

import '../data/fishing_catalog.dart';
import '../data/smithing_catalog.dart';
import '../data/trade_events_catalog.dart';
import '../data/tuning_catalog.dart';
import '../data/town_layout.dart';
import '../models/game_map.dart';
import '../models/trade_events.dart';
import '../models/world_save.dart';
import 'cozy_rules.dart';
import 'town_plan.dart';
import 'town_rules.dart';

export '../models/trade_events.dart';

/// What the host knows of the world when it rolls a new day.
class TradeRollContext {
  const TradeRollContext(
      {required this.seed,
      required this.day,
      this.players = 1,
      this.fishLevel = 0,
      this.smithLevel = 0,
      this.farmLevel = 0,
      this.raftLakes = const {},
      this.lakes = const {},
      this.weather = _clear,
      this.vein,
      this.readyPlots = const [],
      this.hasCrops = false,
      this.cropPlots = const [],
      this.animals = const []});

  static Weather _clear(String _) => Weather.despejado;

  final int seed, day, players;

  /// Best level in the room of each trade.
  final int fishLevel, smithLevel, farmLevel;

  /// Biomes with a raft dock → a water tile of their big lake.
  final Map<String, (int, int)> raftLakes;

  /// Biomes with any lake → a water tile (shoals).
  final Map<String, (int, int)> lakes;

  /// Today's weather of a biome.
  final Weather Function(String biome) weather;

  /// Where a mother vein / collapse could rise: (mine place, biome, x, y).
  final (String, String, int, int)? vein;

  /// Plot keys ready to harvest, and whether anything grows.
  final List<String> readyPlots;
  final bool hasCrops;

  /// Plot keys (`"x,y"`) with something growing: where a pest lands.
  final List<String> cropPlots;

  /// Animal species in the farm.
  final List<String> animals;
}

/// A mastery order of the day (§ 14).
typedef TradeOrder = ({String item, int qty, int credits});

abstract final class TradeEventRules {
  static TuningDef get t => tuning(TuningId.tradeEvents);

  /// Map tile of the fair stall (§ 10): the first free candidate beside
  /// the trader — left (x−2, y+h−1), right (x+w+1, y+h−1), below
  /// (x, y+h+1). Free = inside the map, walkable, not blocked, and with no
  /// build, landmark or decoration on it. `null`: no room, no stall.
  static (int, int)? fairStallTile(TownState town, GameMap map) {
    final l = TownPlan.landmarkOf(town, TownSpot.trader);
    final (ox, oy) = town.origin;
    final x = l.x + ox, y = l.y + oy;
    for (final (cx, cy) in [
      (x - 2, y + l.h - 1),
      (x + l.w + 1, y + l.h - 1),
      (x, y + l.h + 1),
    ]) {
      if (!map.contains(cx, cy)) continue;
      if (!Tile.isWalkable(map.tileAt(cx, cy))) continue;
      if (map.blocked.contains((cx, cy))) continue;
      if (TownRules.buildAt(town, cx, cy) != null) continue;
      if (TownRules.landmarkAt(town, cx, cy) != null) continue;
      if (CozyRules.decorAt(town, cx, cy) != null) continue;
      return (cx, cy);
    }
    return null;
  }

  /// Uniform [0,1) from (seed, day, salt): a 32-bit integer hash.
  static double unit(int seed, int day, int salt) {
    var h = (seed * 0x9E3779B1) ^ (day * 0x85EBCA77) ^ (salt * 0xC2B2AE3D);
    h &= 0xFFFFFFFF;
    h ^= h >> 16;
    h = (h * 0x7FEB352D) & 0xFFFFFFFF;
    h ^= h >> 15;
    h = (h * 0x846CA68B) & 0xFFFFFFFF;
    h ^= h >> 16;
    return h / 4294967296.0;
  }

  static int _pick(int n, double u) => math.min(n - 1, (u * n).floor());

  /// × on normal sales at the trader today (§ 10): `fairSellMult` while
  /// the fair is on, else 1.
  static double fairMult(TradeEventsState st) =>
      st.of(TradeEventKind.fair) == null ? 1.0 : t.d('fairSellMult');

  static bool isFairDay(int day) {
    final every = math.max(1, t.i('fairEvery'));
    return day > 0 && day % every == 0;
  }

  // ---------------- daily roll (§ 1) ----------------

  /// The state for a new day [c.day]: yesterday's events expire and
  /// today's are rolled. Same input → same output.
  static TradeEventsState rollDay(TradeEventsState st, TradeRollContext c) {
    if (c.day == st.day) return st;
    final gate = t.i('minTradeLevel');
    final out = <TradeEvent>[];
    double u(int salt) => unit(c.seed, c.day, salt);
    TradeEvent ev(TradeEventKind k, String place,
            {String? id, int x = 0, int y = 0, int hp = 0}) =>
        TradeEvent(
            kind: k,
            day: c.day,
            place: place,
            id: id,
            x: x,
            y: y,
            hp: hp,
            maxHp: hp);

    // § 2 legendary fish.
    if (c.fishLevel >= gate &&
        c.raftLakes.isNotEmpty &&
        u(1) < t.d('legendChance')) {
      final biomes = c.raftLakes.keys.toList()..sort();
      final b = biomes[_pick(biomes.length, u(2))];
      final w = c.weather(b);
      final ok = [
        for (final l in legendsOf(b))
          if (l.weathers.contains(w)) l
      ];
      if (ok.isNotEmpty) {
        final l = ok[_pick(ok.length, u(3))];
        final (x, y) = c.raftLakes[b]!;
        out.add(ev(TradeEventKind.legend, b, id: l.id, x: x, y: y, hp: l.hp));
      }
    }
    // § 3 mother vein.
    final v = c.vein;
    if (v != null && c.smithLevel >= gate && u(4) < t.d('veinChance')) {
      final tier = kBiomeOres[v.$2]?.tier ?? 1;
      final hp = (t.i('veinHpPerTier') *
              tier *
              (1 + t.d('veinHpPerPlayer') * (math.max(1, c.players) - 1)))
          .round();
      out.add(
          ev(TradeEventKind.vein, v.$1, id: v.$2, x: v.$3, y: v.$4, hp: hp));
    }
    // § 6 collapsed gallery (not on a vein day, it shares the spot).
    if (v != null &&
        c.smithLevel >= gate &&
        out.every((e) => e.kind != TradeEventKind.vein) &&
        u(5) < t.d('collapseChance')) {
      final tier = kBiomeOres[v.$2]?.tier ?? 1;
      out.add(ev(TradeEventKind.collapse, v.$1,
          id: v.$2, x: v.$3, y: v.$4, hp: t.i('collapseHp') * tier));
    }
    // § 4 shoal.
    if (c.lakes.isNotEmpty && u(6) < t.d('shoalChance')) {
      final biomes = c.lakes.keys.toList()..sort();
      final b = biomes[_pick(biomes.length, u(7))];
      final (x, y) = c.lakes[b]!;
      out.add(ev(TradeEventKind.shoal, b, x: x, y: y));
    }
    // § 8 giant crop.
    if (c.readyPlots.isNotEmpty && u(8) < t.d('giantChance')) {
      final plots = [...c.readyPlots]..sort();
      out.add(
          ev(TradeEventKind.giant, '', id: plots[_pick(plots.length, u(9))]));
    }
    // § 9 pests.
    if (c.hasCrops && u(10) < t.d('pestChance')) {
      final plots = [...c.cropPlots]..sort();
      final key = plots.isEmpty ? null : plots[_pick(plots.length, u(14))];
      final xy = key?.split(',').map(int.tryParse).toList();
      out.add(ev(TradeEventKind.pest, '',
          id: key,
          x: xy?[0] ?? 0,
          y: xy != null && xy.length > 1 ? xy[1] ?? 0 : 0,
          hp: t.i('pestHp')));
    }
    // § 11 crossbreed.
    if (c.hasCrops && u(11) < t.d('crossChance')) {
      out.add(ev(TradeEventKind.cross, '', id: kHybridSeed));
    }
    // § 12 rare offspring.
    if (c.animals.isNotEmpty && u(12) < t.d('offspringChance')) {
      final a = [...c.animals]..sort();
      out.add(ev(TradeEventKind.offspring, '', id: a[_pick(a.length, u(13))]));
    }
    // § 10 fair.
    if (isFairDay(c.day)) out.add(ev(TradeEventKind.fair, ''));
    return TradeEventsState(day: c.day, active: out, geodes: st.geodes);
  }

  // ---------------- § 2 legendary fish ----------------

  /// The fish can be reeled now ([dayFrac] in its window).
  static bool legendBites(TradeEvent e, double dayFrac) {
    final l = kTradeLegends[e.id];
    return l != null && dayFrac >= l.from && dayFrac < l.to;
  }

  /// Damage of a won reel round with [helpers] near.
  static int reelDamage(int fishLevel, int helpers) {
    final h = helpers.clamp(0, t.i('legendHelpMax'));
    return ((t.i('legendReelBase') + t.i('legendReelPerLevel') * fishLevel) *
            (1 + t.d('legendHelpBonus') * h))
        .round();
  }

  /// A won round by [who] (helpers [helpers] get a share): `caught` when
  /// the stamina reaches 0.
  static (TradeEvent, bool caught) reel(
      TradeEvent e, String who, int fishLevel, List<String> helpers) {
    final dmg = math.min(e.hp, reelDamage(fishLevel, helpers.length));
    final c = {...e.contrib, who: (e.contrib[who] ?? 0) + dmg};
    for (final h in helpers.take(t.i('legendHelpMax'))) {
      c[h] = (c[h] ?? 0) + 1;
    }
    final next = e.copyWith(hp: e.hp - dmg, contrib: c);
    return (next, next.hp <= 0);
  }

  /// A lost round: the fish heals; `escaped` after too many slips.
  static (TradeEvent, bool escaped) slip(TradeEvent e) {
    final heal = (e.maxHp * t.d('legendHealFrac')).round();
    final next =
        e.copyWith(hp: math.min(e.maxHp, e.hp + heal), slips: e.slips + 1);
    return (next, next.slips >= t.i('legendMaxSlips'));
  }

  /// Rewards of a caught legend: (credits, fishXp) by player. The one who
  /// landed it gets the full reward, helpers `legendHelperShare`.
  static Map<String, (int, int)> legendRewards(TradeEvent e, String landed) {
    final l = kTradeLegends[e.id];
    if (l == null) return const {};
    final xp = t.i('legendFishXp');
    final share = t.d('legendHelperShare');
    return {
      for (final p in e.contrib.keys)
        if (p != landed) p: ((l.credits * share).round(), (xp * share).round()),
      landed: (l.credits, xp),
    };
  }

  // ---------------- § 3 / 6 / 9 pooled hits ----------------

  /// Damage of a pick hit on the mother vein.
  static int veinDamage(int toolPower, int smithLevel) =>
      math.max(1, toolPower) + t.i('veinHitPerLevel') * smithLevel;

  /// [who] deals [dmg] to the pool: the new event and the phases crossed
  /// (each one drops a chrono gem per contributor on the vein).
  static (TradeEvent, int phases) hit(TradeEvent e, String who, int dmg) {
    if (e.hp <= 0 || dmg <= 0) return (e, 0);
    final d = math.min(e.hp, dmg);
    final next = e.copyWith(
        hp: e.hp - d, contrib: {...e.contrib, who: (e.contrib[who] ?? 0) + d});
    return (next, math.min(next.phase, 2) - math.min(e.phase, 2));
  }

  /// Splits [pieces] by [contrib] with the largest remainder; ties by
  /// name. Everyone with ≥ 10 % gets at least one while pieces last.
  static Map<String, int> split(Map<String, int> contrib, int pieces) {
    final total = contrib.values.fold<int>(0, (a, b) => a + b);
    if (total <= 0 || pieces <= 0) return {};
    final names = contrib.keys.toList()..sort();
    final out = <String, int>{};
    final rem = <String, double>{};
    var left = pieces;
    for (final n in names) {
      final exact = pieces * contrib[n]! / total;
      out[n] = exact.floor();
      rem[n] = exact - exact.floor();
      left -= out[n]!;
    }
    // Floor for the big contributors first.
    for (final n in names) {
      if (left <= 0) break;
      if (out[n] == 0 && contrib[n]! * 10 >= total) {
        out[n] = 1;
        rem[n] = -1;
        left--;
      }
    }
    final order = names.toList()
      ..sort((a, b) {
        final c = rem[b]!.compareTo(rem[a]!);
        return c != 0 ? c : a.compareTo(b);
      });
    for (var i = 0; left > 0; i = (i + 1) % order.length, left--) {
      out[order[i]] = out[order[i]]! + 1;
    }
    return {
      for (final e in out.entries)
        if (e.value > 0) e.key: e.value
    };
  }

  /// Loot of a broken mother vein by player: materials and credits
  /// (§ 3). [seed] / [day] drive the geode rolls.
  static Map<String, (Map<String, int>, int)> veinLoot(TradeEvent e, int seed) {
    final ores = kBiomeOres[e.id] ?? kBiomeOres.values.first;
    final rare = split(e.contrib, t.i('veinRarePerTier') * ores.tier);
    final gems = split(e.contrib, t.i('veinGems'));
    final cred = split(e.contrib, t.i('veinCreditsPerTier') * ores.tier);
    final total = e.contrib.values.fold<int>(0, (a, b) => a + b);
    final names = e.contrib.keys.toList()..sort();
    return {
      for (var i = 0; i < names.length; i++)
        names[i]: (
          {
            if ((rare[names[i]] ?? 0) > 0) ores.rare: rare[names[i]]!,
            if ((gems[names[i]] ?? 0) > 0) kGemChrono: gems[names[i]]!,
            if (e.contrib[names[i]]! * 10 >= total &&
                unit(seed, e.day, 100 + i) < t.d('veinGeodeChance'))
              kGeode: 1,
          },
          cred[names[i]] ?? 0,
        )
    };
  }

  /// Reward of a cleared collapse, per contributor.
  static Map<String, int> collapseLoot(TradeEvent e) {
    final ores = kBiomeOres[e.id] ?? kBiomeOres.values.first;
    return {ores.rare: t.i('collapseRare') * ores.tier, kGemChrono: 1};
  }

  /// Damage of a farm tool hit on the pests (§ 9): the hoe's power by
  /// rarity (`10 × (rarity + 1)`) plus the Farming level bonus.
  static int pestDamage(int toolRarity, int farmLevel) =>
      10 * (toolRarity + 1) + t.i('veinHitPerLevel') * farmLevel;

  /// Plots the pest [e] spoils if nobody clears it: the planted ones of
  /// [planted] within one tile of it (§ 9).
  static List<String> pestPlots(TradeEvent e, Iterable<String> planted) {
    if (e.id == null) return const [];
    return [
      for (final k in planted)
        if (() {
          final xy = k.split(',').map(int.tryParse).toList();
          return xy.length == 2 &&
              xy[0] != null &&
              xy[1] != null &&
              (xy[0]! - e.x).abs() <= 1 &&
              (xy[1]! - e.y).abs() <= 1;
        }())
          k
    ]..sort();
  }

  // ---------------- § 4 shoal / § 5 weather fish ----------------

  /// Extra twin chance when fishing at ([tx], [ty]) of [biome].
  static double shoalTwin(TradeEventsState st, String? biome, int tx, int ty) {
    final s = st.of(TradeEventKind.shoal);
    if (s == null || s.place != biome) return 0;
    final r = t.i('shoalReachTiles');
    final dx = s.x - tx, dy = s.y - ty;
    return dx * dx + dy * dy <= r * r ? t.d('shoalTwin') : 0;
  }

  /// The species boosted in [biome] under [w], or `null` (§ 5).
  static String? weatherFish(String biome, Weather w) {
    final want = switch (w) {
      Weather.tormenta => FishRarity.epico,
      Weather.lluvia || Weather.fog || Weather.snow => FishRarity.raro,
      Weather.despejado => null,
    };
    if (want == null) return null;
    for (final f in kFish.values) {
      if (f.biome == biome && f.rarity == want && f.minDepth == 0) return f.id;
    }
    return null;
  }

  // ---------------- § 7 geodes ----------------

  /// What the [n]-th geode of the world holds.
  static Map<String, int> openGeode(int seed, int n, String biome) {
    final u = unit(seed, n, 777);
    if (u < 0.5) return {kGemChrono: 1};
    if (u < 0.85) {
      return {(kBiomeOres[biome] ?? kBiomeOres.values.first).rare: 3};
    }
    return {kGeodeCore: 1};
  }

  // ---------------- § 8 / 11 / 12 claims ----------------

  /// [who] claims [e] (giant crop, crossbreed, offspring) once.
  static TradeEvent? claim(TradeEvent e, String who) =>
      e.got.contains(who) ? null : e.copyWith(got: {...e.got, who});

  // ---------------- § 13 contests ----------------

  /// Records [score] of [who] in contest [kind] on a fair day.
  static TradeEventsState contest(
      TradeEventsState st, String kind, String who, int score) {
    if (st.of(TradeEventKind.fair) == null) return st;
    final cur = st.contests[kind];
    if (cur != null &&
        (cur.$2 > score || (cur.$2 == score && cur.$1.compareTo(who) <= 0))) {
      return st;
    }
    return st.copyWith(contests: {...st.contests, kind: (who, score)});
  }

  // ---------------- § 14 mastery orders ----------------

  /// Today's mastery orders for the highest open [biome].
  static List<TradeOrder> orders(int seed, int day, String biome) {
    final ores = kBiomeOres[biome] ?? kBiomeOres.values.first;
    final fish = [
      for (final f in kFish.values)
        if (f.biome == biome && f.rarity == FishRarity.raro) f.id
    ];
    final mult = isFairDay(day) ? t.d('fairSellMult') : 1.0;
    final cr = (t.i('orderCredits') * ores.tier * mult).round();
    final pool = <(String, int)>[
      (ores.rare, 3 + ores.tier),
      (ores.ingot, 10),
      if (fish.isNotEmpty) (fish.first, 3),
      (kGemChrono, 2),
    ];
    return [
      for (var i = 0; i < math.min(t.i('orderCount'), pool.length); i++)
        () {
          final (item, q) = pool[
              (i + _pick(pool.length, unit(seed, day, 200))) % pool.length];
          return (item: item, qty: q, credits: cr);
        }(),
    ];
  }

  static String orderKey(int i, String who) => '$i#$who';

  // ---------------- § 15 books ----------------

  /// Pages of [book] found in [trophies].
  static int bookPages(Set<String> trophies, String book) =>
      (kTradeBooks[book] ?? const []).where(trophies.contains).length;

  static bool bookDone(Set<String> trophies, String book) {
    final pages = kTradeBooks[book];
    return pages != null && pages.every(trophies.contains);
  }

  static String bookKey(String book) => 'book:$book';

  /// The book can be claimed (complete and not claimed yet).
  static bool canClaimBook(Set<String> trophies, String book) =>
      bookDone(trophies, book) && !trophies.contains(bookKey(book));
}
