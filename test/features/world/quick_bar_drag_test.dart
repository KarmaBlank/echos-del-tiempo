// Decision 10 (ux_journey.md § 4): an item dragged from INVENTARIO takes a
// quick bar slot, saved in GameSettings.quickBar; the slot uses it.
import 'package:echos_del_tiempo/core/settings/game_settings.dart';
import 'package:echos_del_tiempo/features/world/presentation/hud/potion_shortcuts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:echos_del_tiempo/core/settings/settings_providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../game_engine/session_test_helpers.dart';
import '../panel_test_harness.dart';

void main() {
  testWidgets('arrastrar unas semillas a la casilla 5 la ocupa y se guarda',
      (tester) async {
    final c = await pumpPanel(tester,
        profile: newProfile('Ana', 'guerrero'),
        build: (v, c) => Column(children: [
              PotionShortcuts(controller: c, player: v.me!),
              const SizedBox(height: 40),
              Draggable<Object>(
                  data: const QuickBarDrag('seed:trigo'),
                  feedback: const SizedBox(width: 20, height: 20),
                  child: Container(
                      key: const ValueKey('src'),
                      width: 40,
                      height: 40,
                      color: Colors.red)),
            ]));
    final from = tester.getCenter(find.byKey(const ValueKey('src')));
    final to = tester.getCenter(find.byKey(const ValueKey('hud-quick-4')));
    final g = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 50));
    await g.moveTo(to);
    await tester.pump();
    await g.up();
    await tester.pump();
    final container = ProviderScope.containerOf(
        tester.element(find.byType(PotionShortcuts)));
    expect(container.read(gameSettingsProvider).quickBar[4], 'seed:trigo');
    expect(c.quickBar[4], 'seed:trigo');
  });
}
