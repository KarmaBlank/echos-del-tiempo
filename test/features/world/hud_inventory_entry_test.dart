// ux_journey decision 1: INVENTARIO [I] is its own entry of the MENU band
// and opens the inventory panel (a second press closes it).
import 'package:echos_del_tiempo/features/world/presentation/hud/world_hud.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_view.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../panel_test_harness.dart';

void main() {
  testWidgets('INVENTARIO [I] en la banda del MENÚ abre y cierra',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = await pumpPanel(tester,
        profile: PlayerProfile(name: 'Ana', classId: 'guerrero'),
        build: (v, c) => WorldHud(view: v, controller: c));
    final entry = find.byKey(const ValueKey('hud-inventory'));
    expect(entry, findsOneWidget);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('world-frame-top')),
            matching: entry),
        findsOneWidget);
    await tester.tap(entry);
    await tester.pump();
    expect(c.view!.panel, WorldPanel.inventory);
    await tester.tap(entry);
    await tester.pump();
    expect(c.view!.panel, isNull);
  });
}
