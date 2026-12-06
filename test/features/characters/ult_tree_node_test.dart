// Decision 3 (ux_journey.md § 4): the ULT is a special node at the centre
// of the ÁRBOL canvas that opens ÁRBOL › ULT.
import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:echos_del_tiempo/features/world/presentation/panels/character_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../game_engine/session_test_helpers.dart';
import '../panel_test_harness.dart';

void main() {
  testWidgets('ÁRBOL: el nodo ULT del lienzo abre el filtro ULT',
      (tester) async {
    await pumpPanel(tester,
        profile: newProfile('Ana', 'guerrero'),
        build: (v, c) => CharacterPanel(
            view: v, controller: c, initialTab: CharacterTab.tree));
    await tester.pump();
    final node = find.byKey(const ValueKey('tree-ult-node'));
    expect(node, findsOneWidget);
    await tester.tap(node);
    await tester.pump();
    expect(
        tester
            .widget<DsButton>(find.byKey(const ValueKey('tree-filter-ult')))
            .selected,
        isTrue);
    expect(node, findsNothing);
  });
}
