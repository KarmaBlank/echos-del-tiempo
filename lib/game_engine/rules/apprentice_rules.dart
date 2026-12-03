import '../data/biomes_catalog.dart';
import '../models/apprentice.dart';
import '../models/world_save.dart';
import 'resident_milestone_rules.dart';
import 'resident_walk_rules.dart';
import 'sky_rules.dart';
import 'weather_rules.dart';

/// Town names the apprentices are named from (apprentices.md § 4.1).
const kApprenticeNames = <String>[
  'Aldo', 'Brisa', 'Cata', 'Dario', 'Elba', 'Fermin', 'Gala', 'Hugo',
  'Iris', 'Joaquin', 'Lia', 'Mateo', 'Nara', 'Olmo', 'Paz', 'Quino',
  'Rocio', 'Salvio', 'Tera', 'Ulises', 'Vera', 'Wen', 'Yago', 'Zoe',
];

/// Arrival of the neighbours' apprentices (apprentices.md § 2 and § 5,
/// Phase 1). Pure: the host runs [onDay] when the world day changes.
abstract final class ApprenticeRules {
  /// Friendship over this % of the neighbour's max brings the apprentice.
  static const arrivePct = 70;

  /// Highest friendship a neighbour has: the last milestone.
  static int get maxRep => ResidentMilestoneRules.track.last.rep;

  /// Friendship [rep] is strictly over [arrivePct] % of [maxRep].
  static bool overThreshold(int rep) => rep * 100 > maxRep * arrivePct;

  /// [npc] would announce its apprentice today: it lives in a house of
  /// the town (the apprentice gets a bed there), friendship over the
  /// threshold and no apprentice yet.
  static bool canAnnounce(TownState s, String npc) {
    if (biomeNpc(npc) == null || s.apprentices.containsKey(npc)) return false;
    final r = s.resident(npc);
    return r.invited && s.houseOf(npc) != null && overThreshold(r.rep);
  }

  /// Name of the apprentice of [npc]: from [kApprenticeNames] with the
  /// world seed; never a neighbour's name nor another apprentice's.
  static String nameFor(TownState s, String npc) {
    final taken = {
      for (final n in kBiomeNpcs) n.name.toLowerCase(),
      for (final a in s.apprentices.values)
        if (a.npc != npc) a.name.toLowerCase(),
    };
    final free = [
      for (final n in kApprenticeNames)
        if (!taken.contains(n.toLowerCase())) n
    ];
    final i = ResidentWalkRules.hash('apr:$npc', s.sky.seed);
    if (free.isNotEmpty) return free[i % free.length];
    // Never happens with the list above; still unique.
    var k = 2;
    while (taken.contains('${kApprenticeNames.first}$k'.toLowerCase())) {
      k++;
    }
    return '${kApprenticeNames.first}$k';
  }

  /// A new world day [day]: every neighbour over the threshold announces
  /// its apprentice, who arrives the next day; then departures, lost
  /// neighbours (Phase 3, apprentices.md § 9).
  static TownState onDay(TownState s, int day) {
    var out = s;
    for (final n in kBiomeNpcs) {
      if (!canAnnounce(out, n.id)) continue;
      final a = ApprenticeState(n.id,
          name: nameFor(out, n.id), announceDay: day, arrivalDay: day + 1);
      out = out.copyWith(apprentices: {...out.apprentices, n.id: a});
    }
    return departures(out, day);
  }

  // ---------------- Phase 3: departure and rescue (§ 9) ----------------

  /// Daily chance (%) the neighbour leaves once [canLeave].
  static const leaveChancePct = 20;

  /// World days the neighbour waits in its biome: on day
  /// `leftDay + researchDays` without a rescue it is [NeighbourStatus.lost].
  static const researchDays = 5;

  /// Days after the apprentice arrived before the neighbour may leave:
  /// one season (`seasonDays`).
  static int get leaveAfterDays => WeatherRules.seasonDays;

  /// [a]'s neighbour may leave on [day]: at home (never left), the
  /// apprentice arrived and a full season went by.
  static bool canLeave(ApprenticeState a, int day) =>
      a.neighbour == NeighbourStatus.home &&
      a.arrivedBy(day) &&
      day - a.arrivalDay >= leaveAfterDays;

  /// The seeded roll of [day] for [npc] (same world, same day).
  static bool leavesOn(int seed, String npc, int day) =>
      ResidentWalkRules.hash('apr:leave:$npc:$day', seed) % 100 <
      leaveChancePct;

  /// Departures and deadlines of world day [day].
  static TownState departures(TownState s, int day) {
    var apr = s.apprentices;
    for (final a in s.apprentices.values) {
      ApprenticeState? next;
      if (canLeave(a, day) &&
          s.resident(a.npc).invited &&
          leavesOn(s.sky.seed, a.npc, day)) {
        next = a.copyWith(neighbour: NeighbourStatus.researching, leftDay: day);
      } else if (a.neighbour == NeighbourStatus.researching &&
          day >= a.leftDay + researchDays) {
        next = a.copyWith(neighbour: NeighbourStatus.lost);
      }
      if (next != null) apr = {...apr, a.npc: next};
    }
    return identical(apr, s.apprentices) ? s : s.copyWith(apprentices: apr);
  }

  /// [npc] is away from town (researching or lost): its house is empty
  /// and its apprentice runs the shop.
  static bool away(TownState s, String npc) =>
      s.apprentices[npc]?.neighbour.away ?? false;

  /// [npc] is researching in its biome now.
  static bool researching(TownState s, String npc) =>
      s.apprentices[npc]?.neighbour == NeighbourStatus.researching;

  /// [npc] is at its biome camp: it never moved to town, or it is
  /// researching there.
  static bool inCamp(TownState s, String npc) =>
      !s.resident(npc).invited || researching(s, npc);

  /// World days left to accompany [npc] back (≥ 1), or `null`.
  static int? daysLeft(TownState s, String npc, int day) {
    final a = s.apprentices[npc];
    if (a == null || a.neighbour != NeighbourStatus.researching) return null;
    return (a.leftDay + researchDays - day).clamp(1, researchDays);
  }

  /// A player accompanies [npc] back home: `back` for good, or `null` if
  /// it is not researching.
  static TownState? rescue(TownState s, String npc) {
    final a = s.apprentices[npc];
    if (a == null || a.neighbour != NeighbourStatus.researching) return null;
    return s.copyWith(apprentices: {
      ...s.apprentices,
      npc: a.copyWith(neighbour: NeighbourStatus.back),
    });
  }

  /// The apprentices living in town on world day [day].
  static List<ApprenticeState> living(TownState s, int day) => [
        for (final n in kBiomeNpcs)
          if (s.apprentices[n.id] case final a? when a.arrivedBy(day)) a
      ];

  /// Walk id of the apprentice of [npc] (its own cycle).
  static String walkId(String npc) => 'apr:$npc';

  /// Sprite id (manifest `items.vida_npc_apr_<npc>`).
  static String sprite(String npc) => 'npc_apr_$npc';

  /// Where the apprentice of [npc] is (px) at [time]: by day it walks
  /// from the neighbour's door; at night it sleeps there (`null`).
  static (double, double)? position(TownState s, String npc, double time) {
    final a = s.apprentices[npc];
    if (a == null || !a.arrivedBy(s.sky.day)) return null;
    if (SkyRules.isNight(s.sky)) return null;
    final h = s.houseOf(npc);
    if (h == null) return null;
    return ResidentWalkRules.position(s, walkId(npc), h.bounds, time);
  }
}
