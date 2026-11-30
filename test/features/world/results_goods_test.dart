import 'package:echos_del_tiempo/features/missions/presentation/results_panel.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/models/loot.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/session_event.dart';
import 'package:echos_del_tiempo/game_engine/rules/goods_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/session_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../game_engine/session_test_helpers.dart';
import 'fishing_map_harness.dart';

/// Goods gathered outside never reach BOTÍN, and one there never breaks
/// the results screen (missions.md): it turned the whole game grey.
void main() {
  const potion = LootDrop.stack(StackKind.potion, 1);
  final goods = [
    GoodsRules.ore('ore_copper', 2),
    GoodsRules.goldDrop(30),
  ];

  testWidgets('la pantalla de resultados se ve con objetos de oficio',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final h = await FishingMapHarness.pump(tester);
    for (final d in [...goods, potion]) {
      // ignore: invalid_use_of_visible_for_testing_member
      h.c.debugMissionLoot(d);
    }
    final s = h.c.session!.copy()
      ..mode = SessionMode.result
      ..result = MissionResult(
          id: 1,
          missionId: 'm1',
          missionName: 'Prueba',
          success: true,
          rank: MissionRank.s,
          time: 10,
          xp: 0,
          credits: 0,
          bonus: 0,
          bonusPercent: 0,
          kos: 0,
          elites: 0,
          eliteDrops: const [],
          drops: const {},
          timeLeft: 60);
    // ignore: invalid_use_of_visible_for_testing_member
    h.c.debugStep(SessionStep(s, const []));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.byType(ResultsPanel), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('results-tab-loot')));
    await tester.pump(const Duration(milliseconds: 300));
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(ValueKey('results-drop-$i')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('BOTÍN: ni lo juntado afuera ni lo de la misión anterior',
      (tester) async {
    final h = await FishingMapHarness.pump(tester,
        profile: zoneProgression.normalize(PlayerProfile(
            name: 'Ana', classId: 'guerrero', level: 5, unlockedZone: 1)));
    final c = h.c;
    void step(GameSession s, List<LootDrop> drops) {
      // ignore: invalid_use_of_visible_for_testing_member
      c.debugStep(SessionStep(s, [
        for (final d in drops) LootDropEvent(c.localId, d, LootSource.mission)
      ]));
    }

    final town = c.session!.copy();
    step(town.copy(), [...goods, potion]);
    expect(c.view!.missionLoot, isEmpty);

    expect(c.proposeMission(c.zoneStatus(1)!.mission!.id), isTrue);
    c.advance(0.05);
    c.setReady(true);
    c.advance(0.05);
    expect(c.session!.mission, isNotNull);
    final field = c.session!.copy();
    step(field.copy(), [...goods, potion]);
    expect(c.view!.missionLoot, [potion]);

    // Out and back in with no MissionStartedEvent (a saved dungeon).
    step(town.copy(), const []);
    step(field.copy(), const []);
    expect(c.view!.missionLoot, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
