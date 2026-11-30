import 'package:echos_del_tiempo/game_engine/models/town_build.dart';
import 'package:echos_del_tiempo/game_engine/rules/fishing_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

// Fish live in the life bag, or in the lake chest until somebody takes
// them (fishing.md § 2.4).

void main() {
  test('a manual catch goes to the life bag', () {
    final p = newProfile('Ana', 'guerrero');
    final out = FishingRules.addCatch(p, const FishCatch('mojarra_claro', 10));
    expect(out.life.count('mojarra_claro'), 1);
  });

  test('what the lake fishers catch stays in the chest until it is taken',
      () {
    final e = sessionEngine();
    var s = e.addPlayer(e.create(), 'p0', newProfile('Ana', 'guerrero'))!.state;
    final lake = s.town.builds.firstWhere((b) => b.kind == BuildKind.lago);
    s.town = s.town.withBuild(lake.copyWith(chest: {'mojarra_claro': 3}));
    s = wait(e, s, 1.2);
    expect(s.players['p0']!.profile.life.bagTotal, 0);
    expect(s.town.build(lake.id)!.chest, {'mojarra_claro': 3});

    s.town = s.town.withBuild(s.town.build(lake.id)!.copyWith(helper: 1));
    final period = TownRules.helperPeriod([s.players['p0']!.profile]);
    s = wait(e, s, period * 2 + 1.2);
    final n = s.town.build(lake.id)!.chestTotal;
    expect(n, greaterThan(3));
    expect(s.players['p0']!.profile.life.bagTotal, 0);
    final (p, town) =
        TownRules.collectChest(s.players['p0']!.profile, s.town, lake.id)!;
    expect(p.life.bagTotal, n);
    expect(town.build(lake.id)!.chest, isEmpty);
  });
}
