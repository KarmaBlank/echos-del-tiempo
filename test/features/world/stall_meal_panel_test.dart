import 'package:echos_del_tiempo/features/world/presentation/panels/player_stall_panel.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/player_stall.dart';
import 'package:echos_del_tiempo/game_engine/rules/cooking_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/farming_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/stall_rules.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../panel_test_harness.dart';

// Every cooked meal can be put on sale from the stall's own screen
// (player_shop.md § 2, farming.md § 19.4).

void main() {
  for (final m in kMeals.values) {
    testWidgets('MI PUESTO sells the meal ${m.id}', (tester) async {
      for (final q in CropQuality.values) {
        final key = mealKey(m.id, q);
        final cell = 'meal:$key';
        // Eggs and milk have no legendary quality: it can't be cooked.
        if (StallRules.refPrice(cell) == 0) continue;
        final base =
            PlayerProfile(name: 'Ana', classId: 'guerrero', level: 5);
        final c = await pumpPanel(tester,
            profile: base.copyWith(
                life: base.life.copyWith(
                    farm: base.life.farm.copyWith(meals: {key: 2}))),
            build: (v, c) =>
                PlayerStallPanel(key: UniqueKey(), view: v, controller: c));
        await tester.tap(find.byKey(const ValueKey('stall-filter-bag')));
        await tester.pump();
        final id = cell.replaceAll(':', '-').replaceAll('@', '-');
        final item = find.byKey(ValueKey('stall-mine-$id'));
        expect(item, findsOneWidget, reason: cell);
        await tester.tap(item);
        await tester.pump();
        await tester.tap(find.byKey(ValueKey('stall-put1-$id')));
        await tester.pump();
        final life = c.view!.me!.profile.life;
        expect(life.stall.listing(cell)?.qty, 1, reason: cell);
        expect(life.farm.mealCount(key), 1, reason: cell);
        // Saved and loaded with the profile.
        expect(PlayerStall.fromJson(life.stall.toJson()).listing(cell)?.qty, 1,
            reason: cell);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
