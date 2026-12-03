import '../data/biomes_catalog.dart';
import '../models/apprentice.dart';
import '../models/world_save.dart';
import 'resident_milestone_rules.dart';
import 'resident_walk_rules.dart';
import 'sky_rules.dart';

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
  /// its apprentice, who arrives the next day.
  static TownState onDay(TownState s, int day) {
    var out = s;
    for (final n in kBiomeNpcs) {
      if (!canAnnounce(out, n.id)) continue;
      final a = ApprenticeState(n.id,
          name: nameFor(out, n.id), announceDay: day, arrivalDay: day + 1);
      out = out.copyWith(apprentices: {...out.apprentices, n.id: a});
    }
    return out;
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
