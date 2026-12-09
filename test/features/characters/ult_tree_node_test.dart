// ÁRBOL › ULT (ultimates_v2.md § 2.1): no node at the canvas centre; the
// ULT subtab carries NUEVO while a ULT is unseen and opening it
// preselects that ULT and marks it seen.
import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:echos_del_tiempo/features/world/presentation/panels/character_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../game_engine/session_test_helpers.dart';
import '../panel_test_harness.dart';

void main() {
  testWidgets('ÁRBOL: sin nodo ULT en el lienzo; la subpestaña ULT abre',
      (tester) async {
    await pumpPanel(tester,
        profile: newProfile('Ana', 'guerrero'),
        build: (v, c) => CharacterPanel(
            view: v, controller: c, initialTab: CharacterTab.tree));
    await tester.pump();
    expect(find.byKey(const ValueKey('tree-ult-node')), findsNothing);
    expect(find.byKey(const ValueKey('tree-filter-ult-badge')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('tree-filter-ult')));
    await tester.pump();
    expect(
        tester
            .widget<DsButton>(find.byKey(const ValueKey('tree-filter-ult')))
            .selected,
        isTrue);
  });
}
