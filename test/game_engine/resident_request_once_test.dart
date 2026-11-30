import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/resident_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// A resident asks only for what is missing, and each improvement pays
/// once (overworld_biomes.md § 10.4).
void main() {
  const improvements = {
    ResidentRequest.camino,
    ResidentRequest.faro,
    ResidentRequest.huerta,
    ResidentRequest.muelle,
  };
  ResidentState full({int rep = 0, Set<ResidentRequest> met = const {}}) =>
      ResidentState('ilda',
          invited: true,
          house: ResidentRules.t.i('resMaxHouse'),
          rep: rep,
          met: met);

  const home = TownBuild('c1', BuildKind.casa, [TownRect(10, 8, 4, 3)],
      resident: 'ilda', level: 3);
  const lake = TownBuild('l1', BuildKind.lago, [TownRect(15, 8, 4, 3)]);

  test('lo que ya está cerca de su casa no se pide', () {
    const town = TownState(builds: [home, lake]);
    expect(ResidentRules.hasRequested(town, 'ilda', ResidentRequest.muelle),
        isTrue);
    for (var rep = 0; rep < 40; rep++) {
      expect(ResidentRules.nextRequest(full(rep: rep), town: town),
          isNot(ResidentRequest.muelle));
    }
  });

  test('borrar y volver a construir no paga otra vez', () {
    final asked = full().copyWith(request: ResidentRequest.muelle);
    final paid = ResidentRules.fulfill(asked, 5);
    expect(paid.met, {ResidentRequest.muelle});
    // The lake is gone: it still never asks for it again.
    const town = TownState(builds: [home]);
    for (var rep = 0; rep < 40; rep++) {
      expect(ResidentRules.nextRequest(paid.copyWith(rep: rep), town: town),
          isNot(ResidentRequest.muelle));
    }
  });

  test('sin nada que pedir no pide ni se pone descontento', () {
    var r = full(met: improvements);
    for (var day = 1; day < 60; day++) {
      r = ResidentRules.onDay(r, day, town: const TownState(builds: [home]));
    }
    expect(r.request, isNull);
    expect(r.unhappy, isFalse);
  });

  test('la casa se pide por nivel, y lo pagado se guarda', () {
    const low = ResidentState('ilda', house: 1, met: improvements);
    expect(ResidentRules.nextRequest(low), ResidentRequest.casa);
    final upgraded =
        ResidentRules.fulfill(low.copyWith(request: ResidentRequest.casa), 3);
    expect(upgraded.met, isNot(contains(ResidentRequest.casa)));
    expect(ResidentState.fromJson(upgraded.toJson()), upgraded);
    expect(ResidentState.fromJson({'n': 'ilda'})!.met, isEmpty);
  });
}
