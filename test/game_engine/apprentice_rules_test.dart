import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/construction_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/apprentice.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/apprentice_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/sky_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// Arrival of the neighbours' apprentices (apprentices.md § 2, Phase 1).
void main() {
  const ids = ['ilda', 'velda', 'kael', 'brann', 'oren'];

  /// Every neighbour in a house of its own with friendship [rep].
  TownState town(int rep, {int seed = 7}) {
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
      s = next
          .withBuild(free.copyWith(resident: id))
          .withResident(ResidentState(id, invited: true, house: 1, rep: rep));
    }
    return s;
  }

  // The first friendship strictly over 70 % of the max.
  int over() {
    var r = 0;
    while (!ApprenticeRules.overThreshold(r)) {
      r++;
    }
    return r;
  }

  test('llega con amistad por encima del 70 % y no por debajo', () {
    final max = ApprenticeRules.maxRep;
    final r = over();
    expect(r * 100, greaterThan(max * 70));
    expect((r - 1) * 100, lessThanOrEqualTo(max * 70));
    expect(ApprenticeRules.onDay(town(r - 1), 3).apprentices, isEmpty);
    final s = ApprenticeRules.onDay(town(r), 3);
    expect(s.apprentices.keys.toSet(), ids.toSet());
  });

  test('sin casa no llega (la cama es en la casa del vecino)', () {
    final s = const TownState().withResident(
        ResidentState('ilda', invited: true, rep: ApprenticeRules.maxRep));
    expect(ApprenticeRules.onDay(s, 1).apprentices, isEmpty);
  });

  test('llega al día siguiente y no se vuelve a anunciar', () {
    final s = ApprenticeRules.onDay(town(over()), 5);
    final a = s.apprentices['ilda']!;
    expect(a.announceDay, 5);
    expect(a.arrivalDay, 6);
    expect(a.neighbour, NeighbourStatus.home);
    expect(ApprenticeRules.living(s, 5), isEmpty);
    expect(ApprenticeRules.living(s, 6).map((a) => a.npc).toSet(),
        ids.toSet());
    // Later days keep the first one.
    expect(ApprenticeRules.onDay(s, 9).apprentices['ilda'], a);
    // In town by day, from the neighbour's door; asleep at night.
    final day6 = s.copyWith(sky: s.sky.copyWith(day: 6, clock: SkyRules.daySec / 2));
    expect(ApprenticeRules.position(day6, 'ilda', 10), isNotNull);
    final day5 = s.copyWith(sky: s.sky.copyWith(day: 5, clock: SkyRules.daySec / 2));
    expect(ApprenticeRules.position(day5, 'ilda', 10), isNull);
  });

  test('el nombre nunca repite el de un vecino ni el de otro aprendiz', () {
    final neighbours = {for (final n in kBiomeNpcs) n.name.toLowerCase()};
    for (var seed = 0; seed < 40; seed++) {
      final s = ApprenticeRules.onDay(town(over(), seed: seed), 1);
      final names = [for (final a in s.apprentices.values) a.name];
      expect(names.toSet().length, names.length, reason: 'seed $seed');
      for (final n in names) {
        expect(neighbours, isNot(contains(n.toLowerCase())));
      }
    }
    // The same seed, the same names.
    final a = ApprenticeRules.onDay(town(over(), seed: 42), 1);
    final b = ApprenticeRules.onDay(town(over(), seed: 42), 1);
    expect(a.apprentices, b.apprentices);
  });

  test('JSON ida y vuelta, y JSON viejo sin el campo', () {
    final s = ApprenticeRules.onDay(town(over()), 2);
    final back = TownState.fromJson(s.toJson());
    expect(back.apprentices, s.apprentices);
    final lost = s.copyWith(apprentices: {
      'oren': s.apprentices['oren']!.copyWith(neighbour: NeighbourStatus.lost)
    });
    expect(TownState.fromJson(lost.toJson()).apprentices['oren']!.neighbour,
        NeighbourStatus.lost);
    final old = s.toJson()..remove('apr');
    expect(TownState.fromJson(old).apprentices, isEmpty);
    expect(TownState.fromJson(s.farmJson()).apprentices, s.apprentices);
  });
}
