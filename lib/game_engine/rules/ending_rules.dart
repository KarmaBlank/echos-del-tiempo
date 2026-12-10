import '../models/battle_event.dart';
import '../models/era_ending.dart';
import '../models/world_event.dart';
import '../models/world_save.dart';
import 'zone_rules.dart';

/// Who did what in one fight (docs/specs/ending.md § 2.2): damage dealt
/// to the enemies, healing done to the party and the final blow, per
/// party member. Fed with the battle events of each step. Pure.
class FightTally {
  FightTally(this.battleId);

  /// The battle this tally belongs to (a new id starts a new tally).
  final int battleId;

  final damage = <String, int>{};
  final healing = <String, int>{};

  /// Party members, in the order they first showed up.
  final party = <String>[];

  /// Who landed the last knock-out on an enemy.
  String? finalBlow;

  String? _actor;
  final _lastHit = <String, String>{};

  /// Counts [events] of one step; [partyIds] are the players' ids.
  void add(Iterable<BattleEvent> events, Set<String> partyIds) {
    for (final id in partyIds) {
      if (!party.contains(id)) party.add(id);
    }
    for (final ev in events) {
      switch (ev) {
        case ActionEvent(:final actorId):
          _actor = actorId;
        case DamageEvent(:final targetId, :final amount, :final sourceId):
          if (partyIds.contains(targetId)) break;
          final src = sourceId ?? _actor;
          if (src == null || !partyIds.contains(src)) break;
          damage[src] = (damage[src] ?? 0) + amount;
          _lastHit[targetId] = src;
        case HealEvent(:final targetId, :final amount, :final mana):
          final src = _actor;
          if (mana || src == null) break;
          if (!partyIds.contains(src) || !partyIds.contains(targetId)) break;
          healing[src] = (healing[src] ?? 0) + amount;
        case KnockedOutEvent(:final targetId):
          if (partyIds.contains(targetId)) break;
          final by = _lastHit[targetId] ??
              (_actor != null && partyIds.contains(_actor) ? _actor : null);
          if (by != null) finalBlow = by;
        default:
          break;
      }
    }
  }
}

/// One party member as the ending needs it (ending.md § 2.2).
typedef EraMember = ({
  String id,
  String name,
  String classId,
  int level,
  String? ascensionId
});

/// The end of the era (docs/specs/ending.md). Pure.
abstract final class EndingRules {
  /// Id of the heroes statue for EDITAR PUEBLO (`@` + `TownSpot.heroes`).
  static const statueId = '@heroes';

  /// The world's ending is due: the zone [zone] boss (the Devorador, the
  /// last zone) just fell in a won mission and the world has no ending
  /// yet (§ 2.1: once per world).
  static bool due(TownState town, int zone, {required bool won}) =>
      won && zone == ZoneRules.maxZone && town.ending == null;

  /// Highlights of [members] from [tally] (§ 2.2): one per hero at most,
  /// in this order: most damage, final blow, most healing; a hero with
  /// none shows no line.
  static Map<String, (EraHighlight, int)> highlights(
      List<String> members, FightTally? tally) {
    final out = <String, (EraHighlight, int)>{};
    if (tally == null) return out;
    String? best(Map<String, int> m) {
      String? id;
      var v = 0;
      for (final x in members) {
        if (out.containsKey(x)) continue;
        final n = m[x] ?? 0;
        if (n > v) (id, v) = (x, n);
      }
      return id;
    }

    if (best(tally.damage) case final d?) {
      out[d] = (EraHighlight.damage, tally.damage[d]!);
    }
    final fb = tally.finalBlow;
    if (fb != null && members.contains(fb) && !out.containsKey(fb)) {
      out[fb] = (EraHighlight.finalBlow, 0);
    }
    if (best(tally.healing) case final h?) {
      out[h] = (EraHighlight.healing, tally.healing[h]!);
    }
    return out;
  }

  /// The record of the ending (§ 2.1): the members of the final fight on
  /// world [day]. With a [tally], only those who fought it (in co-op,
  /// everyone who took part), in its party order.
  static EraEnding record(int day, List<EraMember> members,
      {FightTally? tally}) {
    var heroes = members;
    if (tally != null && tally.party.isNotEmpty) {
      final fought = [
        for (final id in tally.party)
          if (members.where((m) => m.id == id).firstOrNull case final m?) m
      ];
      if (fought.isNotEmpty) heroes = fought;
    }
    final hl = highlights([for (final m in heroes) m.id], tally);
    return EraEnding(day: day, bosses: ZoneRules.maxZone, heroes: [
      for (final m in heroes)
        EraHero(
            id: m.id,
            name: m.name,
            classId: m.classId,
            level: m.level,
            ascensionId: m.ascensionId,
            highlight: hl[m.id]?.$1 ?? EraHighlight.none,
            value: hl[m.id]?.$2 ?? 0),
    ]);
  }

  /// [town] with its [ending] set (once: an ending already there stays).
  /// The statue's place is frozen as its mark (§ 3) by the caller with
  /// `TownPlan.landmarkOf(town, TownSpot.heroes)`.
  static TownState apply(TownState town, EraEnding ending) =>
      town.ending != null ? town : town.copyWith(ending: ending);

  /// A world event that only belongs to the time before the end (§ 4):
  /// the echoes of the turning point (`preEnding` > 0 in its params).
  static bool isTurningPointEcho(WorldEventDef d) => d.param('preEnding') > 0;

  /// [d] may still roll in a world whose era [ended] (§ 4).
  static bool eventAllowed(WorldEventDef d, {required bool ended}) =>
      !ended || !isTurningPointEcho(d);

  /// The final zone's sky is calm (no longer red) once the era ended (§ 5).
  static bool calmSky(TownState town) => town.ending != null;
}
