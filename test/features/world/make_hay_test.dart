import 'package:echos_del_tiempo/features/world/presentation/panels/trader_panel.dart';
import 'package:echos_del_tiempo/game_engine/data/farming_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/life_skills.dart';
import 'package:echos_del_tiempo/game_engine/rules/animal_rules.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../game_engine/session_test_helpers.dart';
import '../panel_test_harness.dart';

/// HACER HENO: the player chooses which crop (animals.md § 2).
void main() {
  testWidgets('only the chosen crop becomes hay', (tester) async {
    final turnip = cropKey('nabo_claro', CropQuality.normal);
    final rare = cropKey('nabo_claro', CropQuality.raro);
    final p = newProfile('Ana', 'guerrero');
    final c = await pumpPanel(tester,
        profile: p.copyWith(
            life: p.life.copyWith(
                farm: FarmSkills(crops: {turnip: 12, rare: 3}))),
        build: (v, c) => TraderPanel(view: v, controller: c, mode: 0, tab: 3));
    FarmSkills farm() => c.session!.players[c.localId]!.profile.life.farm;

    Future<void> tap(String key) async {
      final f = find.byKey(ValueKey(key));
      await tester.ensureVisible(f);
      await tester.pump();
      await tester.tap(f);
      await tester.pump();
    }

    await tester.pump();
    await tap('ranch-hay-$rare');
    await tap('ranch-hay-make1');
    expect(farm().cropCount(rare), 2);
    expect(farm().cropCount(turnip), 12, reason: 'the other one stays');
    expect(farm().hay, AnimalRules.t.i('hayPerCrop'));
    // Never more than what the bag has.
    await tap('ranch-hay-make10');
    expect(farm().cropCount(rare), 2);
    await tap('ranch-hay-make2');
    expect(farm().cropCount(rare), 0);
    expect(find.byKey(ValueKey('ranch-hay-$rare')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
