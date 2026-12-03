import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/construction_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/apprentice.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/apprentice_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/resident_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// The neighbour leaves to research and can be rescued (apprentices.md
/// § 9, Phase 3).
void main() {
  const ids = ['ilda', 'velda', 'kael', 'brann', 'oren'];

  /// Every neighbour in a house of its own, with its apprentice arrived
  /// on world day 1.
  TownState town({int seed = 7}) {
    var s = TownState(sky: SkyState(seed: seed));
    for (final id in ids) {
      TownState? next;
      for (var y = 2; y < 20 && next == null; y++) {
        for (var x = 2; x < 30 && next == null; x++) {
          next = TownRules.place(s, kCasaId, x, y).town;
        }
      }
      final free = next!.builds
          .lastWhere((b) => b.kind == BuildKind.casa && b.resident == null);
      s = next.withBuild(free.copyWith(resident: id)).withResident(
          ResidentState(id, invited: true, house: 1, rep: ApprenticeRules.maxRep));
    }
    return s.copyWith(apprentices: {
      for (final id in ids)
        id: ApprenticeState(id, name: 'A$id', announceDay: 0, arrivalDay: 1),
    });
  }

  /// Runs the day tick from day 1 to [to]; the day each neighbour left.
  (TownState, Map<String, int>) run(TownState s, int to) {
    final left = <String, int>{};
    for (var d = 1; d <= to; d++) {
      s = ApprenticeRules.onDay(s, d);
      for (final a in s.apprentices.values) {
        if (a.neighbour != NeighbourStatus.home) left.putIfAbsent(a.npc, () => d);
      }
    }
    return (s, left);
  }

  test('nadie se va antes de una estación', () {
    final season = ApprenticeRules.leaveAfterDays;
    expect(season, greaterThan(0));
    final (s, left) = run(town(), season);
    expect(left, isEmpty);
    for (final a in s.apprentices.values) {
      expect(ApprenticeRules.canLeave(a, season), isFalse);
      expect(ApprenticeRules.canLeave(a, season + 1), isTrue);
    }
  });

  test('se va tarde o temprano y es igual con la misma semilla', () {
    final (a, leftA) = run(town(seed: 11), 200);
    final (b, leftB) = run(town(seed: 11), 200);
    expect(leftA.keys.toSet(), ids.toSet());
    expect(leftA, leftB);
    expect(a.apprentices, b.apprentices);
    for (final d in leftA.values) {
      expect(d, greaterThan(1 + ApprenticeRules.leaveAfterDays - 1));
    }
    // Another world, other days (at least one differs).
    final (_, leftC) = run(town(seed: 12345), 200);
    expect(leftC, isNot(leftA));
  });

  test('sin rescate, al plazo queda perdido; el aprendiz sigue', () {
    final s0 = town();
    final a = s0.apprentices['kael']!
        .copyWith(neighbour: NeighbourStatus.researching, leftDay: 10);
    var s = s0.copyWith(apprentices: {...s0.apprentices, 'kael': a});
    for (var d = 10; d < 10 + ApprenticeRules.researchDays; d++) {
      s = ApprenticeRules.departures(s, d);
      expect(s.apprentices['kael']!.neighbour, NeighbourStatus.researching);
      expect(ApprenticeRules.daysLeft(s, 'kael', d), 10 + 5 - d);
    }
    s = ApprenticeRules.departures(s, 10 + ApprenticeRules.researchDays);
    expect(s.apprentices['kael']!.neighbour, NeighbourStatus.lost);
    expect(ApprenticeRules.living(s, 20).map((a) => a.npc), contains('kael'));
    expect(ApprenticeRules.rescue(s, 'kael'), isNull);
    // Lost stays lost; never leaves again.
    expect(ApprenticeRules.departures(s, 99).apprentices['kael']!.neighbour,
        NeighbourStatus.lost);
  });

  test('el beneficio del pueblo sigue mientras investiga o si se pierde', () {
    final s0 = town();
    final before = {
      for (final r in NpcRole.values) r: ResidentRules.bonus(s0, r)
    };
    for (final st in [NeighbourStatus.researching, NeighbourStatus.lost]) {
      final s = s0.copyWith(apprentices: {
        for (final a in s0.apprentices.values)
          a.npc: a.copyWith(neighbour: st, leftDay: 9),
      });
      for (final r in NpcRole.values) {
        expect(ResidentRules.bonus(s, r), before[r], reason: '$st $r');
        expect(ResidentRules.bonus(s, r), greaterThan(0));
      }
      // The house is empty and the shop still sells (through the apprentice).
      for (final id in ids) {
        expect(ApprenticeRules.away(s, id), isTrue);
        expect(ResidentRules.position(s, id, 100, night: false), isNull);
      }
      expect(ResidentRules.living(s).length, ids.length);
    }
  });

  test('rescatado: vuelve a casa para siempre, con las dos ayudas', () {
    final s0 = town();
    final a = s0.apprentices['oren']!
        .copyWith(neighbour: NeighbourStatus.researching, leftDay: 10);
    var s = s0.copyWith(apprentices: {...s0.apprentices, 'oren': a});
    expect(ApprenticeRules.inCamp(s, 'oren'), isTrue);
    expect(ApprenticeRules.rescue(s, 'ilda'), isNull);
    s = ApprenticeRules.rescue(s, 'oren')!;
    expect(s.apprentices['oren']!.neighbour, NeighbourStatus.back);
    expect(ApprenticeRules.away(s, 'oren'), isFalse);
    expect(ApprenticeRules.inCamp(s, 'oren'), isFalse);
    expect(ResidentRules.position(s, 'oren', 100, night: false), isNotNull);
    expect(ApprenticeRules.living(s, 12).map((a) => a.npc), contains('oren'));
    // The deadline no longer applies and it never leaves again.
    final later = run(s, 300).$1;
    expect(later.apprentices['oren']!.neighbour, NeighbourStatus.back);
  });

  test('guardado ida y vuelta y guardado viejo', () {
    final (s, _) = run(town(seed: 11), 60);
    final back = TownState.fromJson(s.toJson());
    expect(back.apprentices, s.apprentices);
    final r = s.apprentices.values
        .firstWhere((a) => a.neighbour != NeighbourStatus.home);
    expect(r.leftDay, greaterThan(0));
    expect(back.apprentices[r.npc]!.leftDay, r.leftDay);
    // A Phase 2 save: no `ld`, no `st`.
    final old = s.toJson();
    old['apr'] = [
      for (final v in old['apr'] as List)
        {...(v as Map)}..remove('ld')..remove('st'),
    ];
    final o = TownState.fromJson(old);
    for (final a in o.apprentices.values) {
      expect(a.neighbour, NeighbourStatus.home);
      expect(a.leftDay, 0);
    }
  });
}
