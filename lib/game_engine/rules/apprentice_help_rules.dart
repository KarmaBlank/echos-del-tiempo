import '../models/player_profile.dart';
import '../models/world_event.dart';
import '../models/world_save.dart';
import 'progression_rules.dart';
import 'resident_walk_rules.dart';
import 'world_event_rules.dart';

/// Rumour lines Velda's apprentice tells (`ui.town.apprentice.rumor.<i>`).
const kApprenticeRumors = 8;

/// The daily helps of the apprentices (apprentices.md § 3 and § 7, Phase
/// 2a): Velda's rumour, Ilda's potion and Oren's forecast. Pure; the
/// host runs [onDay] and [takeGift], every peer only shows.
abstract final class ApprenticeHelpRules {
  static const velda = 'velda', ilda = 'ilda', oren = 'oren';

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
}
