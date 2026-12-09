import 'package:echos_del_tiempo/features/world/presentation/hud/tracked_quests_hud.dart';
import 'package:echos_del_tiempo/game_engine/data/farming_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/life_skills.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/first_dungeon_guide_rules.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../panel_test_harness.dart';

/// One notice per tracked order, and none once it is complete
/// (roles.md § 8.3).
void main() {
  const order = ResidentState('brann',
      invited: true, order: 'chile_volcan', orderN: 3, orders: 4);
  final toast = find.byWidgetPredicate((w) => switch (w.key) {
        ValueKey(value: final String v) => v.startsWith('hud-quest-toast'),
        _ => false,
      });

  Future<Future<void> Function(int have, {bool tracked, bool order})> hud(
      WidgetTester tester) async {
    final state = ValueNotifier((0, true, true));
    addTearDown(state.dispose);
    final base = PlayerProfile(name: 'Ana', classId: 'guerrero', level: 12);
    await pumpPanel(tester,
        profile: base,
        build: (v, c) => ValueListenableBuilder(
            valueListenable: state,
            builder: (context, s, _) {
              final (have, tracked, has) = s;
              return TrackedQuestsHud(
                  profile: base.copyWith(
                      tracked: [if (tracked) 'orden:brann'],
                      life: LifeSkills(
                          farm: FarmSkills(crops: {
                        if (have > 0)
                          cropKey('chile_volcan', CropQuality.normal): have
                      }))),
                  town: has
                      ? const TownState().withResident(order)
                      : const TownState(),
                  onOpen: (_) {});
            }));
    return (int have, {bool tracked = true, bool order = true}) async {
      state.value = (have, tracked, order);
      await tester.pump();
    };
  }

  testWidgets('several pickups: one notice, then the final one, then none',
      (tester) async {
    final set = await hud(tester);
    await set(1);
    expect(toast, findsOneWidget);
    await set(2);
    expect(toast, findsOneWidget, reason: 'the same one, updated');
    expect(find.textContaining('(2/3)'), findsOneWidget);
    await set(3);
    expect(toast, findsOneWidget);
    expect(find.textContaining('Lista para entregar'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(toast, findsNothing);
    for (final n in [4, 5, 6]) {
      await set(n);
      expect(toast, findsNothing, reason: 'already complete');
    }
  });

  testWidgets('an order that is not tracked says nothing', (tester) async {
    final set = await hud(tester);
    await set(0, tracked: false);
    for (final n in [1, 2, 3]) {
      await set(n, tracked: false);
      expect(toast, findsNothing);
    }
  });

  testWidgets('it goes away when untracked or delivered', (tester) async {
    final set = await hud(tester);
    await set(1);
    expect(toast, findsOneWidget);
    await set(1, tracked: false);
    expect(toast, findsNothing);
    await set(1);
    await set(2);
    expect(toast, findsOneWidget);
    await set(0, order: false);
    expect(toast, findsNothing);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('guía de la primera mazmorra: paso actual y siguiente',
      (tester) async {
    final base = PlayerProfile(name: 'Ana', classId: 'guerrero');
    await pumpPanel(tester,
        profile: base,
        build: (v, c) => TrackedQuestsHud(
            profile: base,
            town: const TownState(),
            guide: FirstDungeonStep.travel,
            onOpen: (_) {}));
    expect(find.byKey(const ValueKey('hud-guide')), findsOneWidget);
    expect(find.byKey(const ValueKey('hud-guide-travel')), findsOneWidget);
    expect(find.byKey(const ValueKey('hud-guide-enter')), findsOneWidget);
    expect(find.byKey(const ValueKey('hud-guide-fountain')), findsNothing);
    // With the guide, no "nothing tracked" line.
    expect(find.byKey(const ValueKey('hud-tracked-none')), findsNothing);
  });
}
