// Decision 8 (ux_journey.md § 4): one CASAS Y HABITANTES panel with the
// CASAS · HABITANTES subtabs.
import 'package:echos_del_tiempo/features/world/presentation/panels/house_assign_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../game_engine/session_test_helpers.dart';
import '../panel_test_harness.dart';

void main() {
  testWidgets('CASAS Y HABITANTES: subtabs CASAS y HABITANTES',
      (tester) async {
    await pumpPanel(tester,
        profile: newProfile('Ana', 'guerrero'),
        build: (v, c) => HouseAssignPanel(controller: c, residents: true));
    expect(find.byKey(const ValueKey('panel-houses')), findsOneWidget);
    expect(find.byKey(const ValueKey('panel-residents')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('houses-tab-houses')));
    await tester.pump();
    expect(find.byKey(const ValueKey('panel-residents')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('houses-tab-residents')));
    await tester.pump();
    expect(find.byKey(const ValueKey('panel-residents')), findsOneWidget);
  });
}
