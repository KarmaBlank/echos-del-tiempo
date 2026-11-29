// Levelling up a resident's house (overworld_biomes.md § 10.4): talk to
// them, CASA, SUBIR NIVEL, or click the house in EDITAR PUEBLO. The grey button says what is missing.
import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:echos_del_tiempo/features/world/presentation/panels/biome_npc_panel.dart';
import 'package:echos_del_tiempo/features/world/presentation/panels/town_edit_overlay.dart';
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/construction_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/life_skills.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/resident_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../game_engine/session_test_helpers.dart';
import '../panel_test_harness.dart';

final _ilda = biomeNpc('ilda')!;

TownState _town() {
  var town =
      const TownState().withResident(const ResidentState('ilda', rep: 3));
  town = ResidentRules.invite(town, 'ilda')!;
  for (var y = 2; y < 20; y++) {
    for (var x = 2; x < 30; x++) {
      final placed = TownRules.place(town, kCasaId, x, y).town;
      if (placed != null) {
        return ResidentRules.assign(placed, 'ilda', placed.houses.single.id)!;
      }
    }
  }
  throw StateError('no room for a house');
}

PlayerProfile _profile(int planks) {
  final c = ResidentRules.investCost(_ilda, 2);
  return progression.normalize(PlayerProfile(
    name: 'Ana',
    classId: 'guerrero',
    credits: c.cost.gold,
    life: LifeSkills(
      crafts: {'tabla': planks},
      farm: FarmSkills(crops: {'${c.loot}@0': c.lootN}),
    ),
  ));
}

void main() {
  final need = ResidentRules.investCost(_ilda, 2).cost.mats['tabla']!;
  for (final enough in const [true, false]) {
    testWidgets('CASA > SUBIR NIVEL, enough planks: $enough', (tester) async {
      final c = await pumpPanel(tester,
          profile: _profile(enough ? need : need - 1),
          build: (v, c) => BiomeNpcPanel(view: v, controller: c));
      c.session!.town = _town();
      await tester.pump();
      c.openResident(_ilda);
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('ds-dialogue-text')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('npc-group-bond')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('npc-choice-casa')));
      await tester.pump();
      final button = find.byKey(const ValueKey('house-invest-ilda'));
      expect(button.hitTestable(), findsOneWidget);
      final b = tester.widget<DsButton>(button);
      if (!enough) {
        expect(b.onPressed, isNull);
        expect(b.tooltip, isNotNull);
        return;
      }
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(c.town.houseOf('ilda')!.level, 2);
      expect(tester.takeException(), isNull);
    });

    for (final size in const [Size(1280, 720), Size(1920, 1080)]) {
      testWidgets(
          'EDITAR PUEBLO > house > SUBIR NIVEL at ${size.width.toInt()}, '
          'enough planks: $enough', (tester) async {
        final c = await pumpPanel(tester,
            profile: _profile(enough ? need : need - 1),
            build: (v, c) => TownEditOverlay(controller: c));
        tester.view.physicalSize = size;
        c.session!.town = _town();
        await tester.pump();
        expect(c.enterTownEdit(), isTrue);
        final h = c.town.houseOf('ilda')!;
        final r = h.bounds;
        c.editClick(r.x + r.w ~/ 2, r.y + r.h ~/ 2);
        expect(c.editSelected?.id, h.id);
        await tester.pumpAndSettle();
        final up = find.byKey(const ValueKey('town-edit-house-up-ilda'));
        expect(up.hitTestable(), findsOneWidget);
        if (enough) {
          await tester.tap(up);
          await tester.pumpAndSettle();
          expect(c.town.houseOf('ilda')!.level, 2);
        } else {
          expect(tester.widget<DsButton>(up).onPressed, isNull);
          expect(tester.widget<DsButton>(up).tooltip, isNotNull);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
