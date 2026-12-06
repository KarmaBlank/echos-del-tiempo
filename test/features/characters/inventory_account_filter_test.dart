// Decision 1 (ux_journey.md § 4): INVENTARIO's stash button is the CUENTA
// filter: the account stash in the same panel, back with PERSONAJE.
import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:echos_del_tiempo/features/world/presentation/panels/character_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../game_engine/session_test_helpers.dart';
import '../panel_test_harness.dart';

void main() {
  testWidgets('INVENTARIO: CUENTA muestra el alijo en el mismo panel',
      (tester) async {
    await pumpPanel(tester,
        profile: newProfile('Ana', 'guerrero'),
        build: (v, c) => CharacterPanel(view: v, controller: c));
    expect(find.byKey(const ValueKey('inv-account')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('inv-stash')));
    await tester.pump();
    expect(find.byKey(const ValueKey('inv-account')), findsOneWidget);
    expect(
        tester
            .widget<DsButton>(find.byKey(const ValueKey('inv-filter-account')))
            .selected,
        isTrue);
    await tester.tap(find.byKey(const ValueKey('inv-filter-own')));
    await tester.pump();
    expect(find.byKey(const ValueKey('inv-account')), findsNothing);
  });
}
