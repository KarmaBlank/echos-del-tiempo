import '../data/biomes_catalog.dart';
import '../models/player_profile.dart';
import '../models/world_event.dart';
import '../models/world_save.dart';
import 'progression_rules.dart';
import 'resident_rules.dart';
import 'resident_walk_rules.dart';
import 'world_event_rules.dart';

/// Rumour lines Velda's apprentice tells (`ui.town.apprentice.rumor.<i>`).
const kApprenticeRumors = 8;

/// The daily helps of the apprentices (apprentices.md § 3 and § 7, Phase
/// 2a): Velda's rumour, Ilda's potion and Oren's forecast. Pure; the
/// host runs [onDay] and [takeGift], every peer only shows.
abstract final class ApprenticeHelpRules {
  static const velda = 'velda', ilda = 'ilda', oren = 'oren';
  static const kael = 'kael', brann = 'brann';

  /// Oren's apprentice is right this % of the days (§ 4.5).
  static const forecastRightPct = 75;

  /// The apprentice of [npc] lives in town on world day [day].
  static bool present(TownState s, String npc, int day) =>
      s.apprentices[npc]?.arrivedBy(day) ?? false;

  // ---------------- Velda: the rumour of the day ----------------

  /// Index of the rumour of world day [day] (`null` without Velda's
  /// apprentice). Same world seed and day, same rumour.
  static int? rumor(TownState s, int day) => present(s, velda, day)
      ? ResidentWalkRules.hash('apr:rumor:$day', s.sky.seed) %
          kApprenticeRumors
      : null;

  // ---------------- Ilda: the potion of the day ----------------

  /// `town.daily` key of [player] taking Ilda's potion on [day] (it ends
  /// in `:<day>`, so the day change clears it).
  static String giftKey(String player, int day) => 'apr:gift:$player:$day';

  /// [player] can take today's potion: Ilda's apprentice is in town and
  /// the potion was not taken yet today.
  static bool giftReady(TownState s, String player) {
    final day = s.sky.day;
    return present(s, ilda, day) &&
        !s.daily.containsKey(giftKey(player, day));
  }

  /// [player] (with [profile]) takes today's potion: an Éter (the
  /// special potion that brings a fallen ally back with all its life).
  /// `null` when not ready or the stack is full (it stays in the chest).
  static (TownState, PlayerProfile)? takeGift(
      TownState s, String player, PlayerProfile profile) {
    if (!giftReady(s, player)) return null;
    if (profile.aethers >= ProgressionRules.maxItems) return null;
    return (
      s.copyWith(daily: {...s.daily, giftKey(player, s.sky.day): 1}),
      profile.copyWith(aethers: profile.aethers + 1),
    );
  }

  // ---------------- Oren: tomorrow's forecast ----------------

  /// What world day [today] + 1 really brings with the events state of
  /// [s]: the first world event that starts, else the first roaming
  /// elite, else `''` (nothing). [ctx] is the roll context of tomorrow.
  static String truth(TownState s, int today, WorldEventsConfig cfg,
      WorldEventContext ctx) {
    final (_, started) =
        WorldEventRules.onDay(s.events, today + 1, cfg, ctx: ctx);
    for (final a in started) {
      final d = cfg.def(a.def);
      if (d != null && !WorldEventRules.isDeep(d)) return a.def;
    }
    for (final a in started) {
      final d = cfg.def(a.def);
      if (d != null && WorldEventRules.isFoe(d)) return a.def;
    }
    return '';
  }

  /// Oren's apprentice is right about tomorrow on [today] (seeded).
  static bool rightOn(int seed, int today) =>
      ResidentWalkRules.hash('apr:oren:$today', seed) % 100 <
      forecastRightPct;

  /// What Oren's apprentice says on [today] about tomorrow: [truth] on
  /// the right days ([rightOn]), else another plausible answer (another
  /// event or elite, or nothing), picked with the seed.
  static String forecast(TownState s, int today, WorldEventsConfig cfg,
      WorldEventContext ctx) {
    final real = truth(s, today, cfg, ctx);
    final seed = s.sky.seed;
    if (rightOn(seed, today)) return real;
    final wrong = [
      if (real.isNotEmpty) '',
      for (final d in cfg.events)
        if (d.enabled &&
            d.id != real &&
            (!WorldEventRules.isDeep(d) || WorldEventRules.isFoe(d)))
          d.id,
    ];
    if (wrong.isEmpty) return real;
    return wrong[ResidentWalkRules.hash('apr:lie:$today', seed) % wrong.length];
  }

  /// A new world day [day] (host, after the world events of the day):
  /// Oren's apprentice makes its forecast for tomorrow, once per day.
  /// [ctx] is the roll context of day [day] + 1.
  static TownState onDay(TownState s, int day, WorldEventsConfig cfg,
      WorldEventContext ctx) {
    final a = s.apprentices[oren];
    if (a == null || !a.arrivedBy(day)) return s;
    if (a.forecast != null && a.forecastDay == day) return s;
    final f = forecast(s, day, cfg, ctx);
    return s.copyWith(apprentices: {
      ...s.apprentices,
      oren: a.copyWith(forecast: f, forecastDay: day),
    });
  }

  /// The forecast to show on [day]: Oren's apprentice made it today.
  static String? forecastToday(TownState s, int day) {
    final a = s.apprentices[oren];
    if (a == null || !a.arrivedBy(day) || a.forecastDay != day) return null;
    return a.forecast;
  }
  // ---------------- Phase 2b (apprentices.md § 8) ----------------

  /// Brann's apprentice: one free fusion every this many world days.
  static const fusionEveryDays = 3;

  /// `ApprenticeState.uses` key of [help] used by [player].
  static String useKey(String help, String player) => '$help:$player';

  /// World days until [player] can use [help] of the apprentice of [npc]
  /// again (every [every] days): 0 = ready; `null` without the
  /// apprentice in town on [day].
  static int? daysLeft(
      TownState s, String npc, String help, String player, int day, int every) {
    if (!present(s, npc, day)) return null;
    final last = s.apprentices[npc]!.uses[useKey(help, player)];
    if (last == null) return 0;
    final left = last + every - day;
    return left < 0 ? 0 : left;
  }

  /// [s] after [player] used [help] of the apprentice of [npc] on [day].
  static TownState markUse(
      TownState s, String npc, String help, String player, int day) {
    final a = s.apprentices[npc];
    if (a == null) return s;
    return s.copyWith(apprentices: {
      ...s.apprentices,
      npc: a.copyWith(uses: {...a.uses, useKey(help, player): day}),
    });
  }

  // ---------------- Brann: free fusion ----------------

  static const fusionHelp = 'fuse';

  /// Days until [player]'s next free fusion (0 = the next one is free;
  /// `null` without Brann's apprentice).
  static int? freeFusionIn(TownState s, String player) => daysLeft(
      s, brann, fusionHelp, player, s.sky.day, fusionEveryDays);

  /// The next fusion of [player] at the town forge costs no gold.
  static bool freeFusionReady(TownState s, String player) =>
      freeFusionIn(s, player) == 0;

  /// [before] after a paid step [run] done for free: [run] gets a purse
  /// big enough for any price and the gold comes back untouched (what
  /// else it spends, materials or a sacrificed weapon, still goes).
  /// `null` if [run] fails or charges no gold (nothing to make free).
  static PlayerProfile? withoutGold(
      PlayerProfile before, PlayerProfile? Function(PlayerProfile) run) {
    const purse = 1 << 40;
    final got = run(before.copyWith(credits: before.credits + purse));
    if (got == null || got.credits >= before.credits + purse) return null;
    return got.copyWith(credits: before.credits);
  }

  /// [s] after [player] spent the free fusion today.
  static TownState useFreeFusion(TownState s, String player) =>
      markUse(s, brann, fusionHelp, player, s.sky.day);

  // ---------------- Brann and Ilda: rare wares ----------------

  /// Rare minerals Brann's apprentice sells: the top tiers of the mining
  /// catalogue (`kSmithMaterials`).
  static const brannRare = ['ore_echo', 'rare_magma', 'rare_sand'];

  /// What the apprentice of [npc] adds to its neighbour's shop on [day]
  /// (id -> price in gold): Brann's, the rare minerals at the resident
  /// ware price; Ilda's, the rare and legendary seeds of her biome at the
  /// neighbour's own prices (the legendary at three times the rare, as
  /// the neighbour sells it at its top level). Empty without it.
  static Map<String, int> wares(TownState s, String npc, int day) {
    if (!present(s, npc, day)) return const {};
    switch (npc) {
      case brann:
        return {
          for (final id in brannRare)
            if (ResidentRules.warePrice(id) case final p when p > 0) id: p,
        };
      case ilda:
        final lay = kBiomeBases.values.where((b) => b.npc.id == ilda).firstOrNull;
        if (lay == null) return const {};
        final n = lay.npc;
        final top = n.seeds.values.fold<int>(0, (a, b) => a > b ? a : b);
        return {
          for (final id in n.seeds.keys.skip(1)) id: n.seeds[id]!,
          for (final id in lay.seeds.keys)
            if (!n.seeds.containsKey(id)) id: top * 3,
        };
    }
    return const {};
  }

  // ---------------- Velda: the secret room ----------------

  /// Velda's apprentice marks the secret rooms of every dungeon floor.
  static bool marksSecrets(TownState s, int day) => present(s, velda, day);

  // ---------------- Kael: the practice dummy ----------------

  /// Where Kael's practice dummy stands (px): the tile right of the
  /// bottom-right corner of Kael's house. `null` without the apprentice
  /// or the house.
  static (double, double)? dummyAt(TownState s, int day) {
    if (!present(s, kael, day)) return null;
    final h = s.houseOf(kael);
    if (h == null) return null;
    final b = h.bounds;
    final (ox, oy) = s.origin;
    return ((b.right + ox + 0.5) * 16, (b.bottom - 1 + oy + 0.5) * 16);
  }

  /// The number hit [n] on the dummy shows: [attack] ± 10 %, and a
  /// critical ([critChance], × [critMultiplier]) on some hits. Seeded by
  /// [n]; nothing is given or taken.
  static (int, bool) dummyHit(
      int attack, double critChance, double critMultiplier, int n) {
    final base = attack < 1 ? 1 : attack;
    final v = ResidentWalkRules.hash('apr:dummy:$n', 7) % 21 - 10;
    final crit =
        ResidentWalkRules.hash('apr:dummy:crit:$n', 11) % 1000 < critChance * 1000;
    var dmg = (base * (100 + v) / 100).round();
    if (crit) dmg = (dmg * critMultiplier).round();
    return (dmg < 1 ? 1 : dmg, crit);
  }

  // ---------------- Kael: the daily drill (apprentices.md § 10) ----------------

  /// Hits the "hit the dummy" drill asks for.
  static const drillHits = 5;

  /// The host takes at most one dummy hit per player this often (s).
  static const drillGapSec = 0.4;

  /// How far from the dummy the host takes a hit (px): the slash reach
  /// plus some slack for latency.
  static const drillReach = 30.0 + 10;

  /// The drill XP: this % of what is left to the next level.
  static const drillXpPct = 7;

  /// Extra % of the drill XP for a player below the world average level.
  static const drillCatchUpPct = 50;

  /// `town.daily` key of [player]'s drill progress on [day].
  static String drillKey(String player, int day) => 'apr:drill:$player:$day';

  /// `town.daily` key of [player]'s hits sent to the drill on [day] (the
  /// crit roll counter).
  static String drillTriesKey(String player, int day) =>
      'apr:drillN:$player:$day';

  /// Today's drill of [player]: seeded by the world seed, the day and the
  /// player. `null` without Kael's apprentice in town.
  static DrillKind? drill(TownState s, String player, int day) {
    if (!present(s, kael, day)) return null;
    final h = ResidentWalkRules.hash('apr:drill:$player:$day', s.sky.seed);
    return DrillKind.values[h % DrillKind.values.length];
  }

  /// Progress needed to finish a drill of [k].
  static int drillGoal(DrillKind k) => k == DrillKind.hits ? drillHits : 1;

  /// [player]'s progress in today's drill (0..[drillGoal]).
  static int drillProgress(TownState s, String player, int day) =>
      s.daily[drillKey(player, day)] ?? 0;

  /// [player] finished today's drill.
  static bool drillDone(TownState s, String player, int day) {
    final k = drill(s, player, day);
    return k != null && drillProgress(s, player, day) >= drillGoal(k);
  }

  /// The host takes a dummy hit of [player] at ([px], [py]) at session time
  /// [now] (s; its last one at [lastHit]): Kael's apprentice in town, the
  /// drill not done, the dummy at [dummy] within [drillReach] and no hit in
  /// the last [drillGapSec]. The crit is rolled with the seed and
  /// [critChance]. `null` when rejected; else the new town, the crit and
  /// whether this hit finished the drill.
  static DrillHit? drillHit(
    TownState s,
    String player, {
    required (double, double)? dummy,
    required double px,
    required double py,
    required double now,
    double? lastHit,
    required double critChance,
  }) {
    final day = s.sky.day;
    final k = drill(s, player, day);
    if (k == null || dummy == null) return null;
    if (drillDone(s, player, day)) return null;
    final dx = px - dummy.$1, dy = py - dummy.$2;
    if (dx * dx + dy * dy > drillReach * drillReach) return null;
    if (lastHit != null && now - lastHit < drillGapSec) return null;
    final n = s.daily[drillTriesKey(player, day)] ?? 0;
    final crit = ResidentWalkRules.hash(
                'apr:drill:crit:$player:$day:$n', s.sky.seed) %
            1000 <
        critChance * 1000;
    var prog = drillProgress(s, player, day);
    if (k == DrillKind.hits || crit) prog++;
    final done = prog >= drillGoal(k);
    return (
      town: s.copyWith(daily: {
        ...s.daily,
        drillTriesKey(player, day): n + 1,
        drillKey(player, day): prog,
      }),
      crit: crit,
      done: done,
    );
  }

  /// The drill XP for [profile]: [drillXpPct] % of the XP it still needs
  /// for its next level ([need] = XP of that level), + [drillCatchUpPct] %
  /// of it when its level is below [avgLevel] (the world average).
  static int drillXp(PlayerProfile profile, int need, double avgLevel) {
    final left = need - profile.xp;
    if (left <= 0) return 0;
    final base = (left * drillXpPct / 100).round();
    return profile.level < avgLevel
        ? base + (base * drillCatchUpPct / 100).round()
        : base;
  }
}

/// What Kael's apprentice asks for today (apprentices.md § 10).
enum DrillKind {
  /// Hit the dummy [ApprenticeHelpRules.drillHits] times.
  hits,

  /// Land a critical hit on the dummy.
  crit,
}

/// A dummy hit the host took: the new town, the crit and the drill done.
typedef DrillHit = ({TownState town, bool crit, bool done});
