import 'package:echos_del_tiempo/features/world/presentation/panels/helper_panel.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../game_engine/session_test_helpers.dart';
import '../panel_test_harness.dart';

/// Coop and barn helpers are ranchers, never fishers (animals.md § 6).
void main() {
  for (final kind in const [BuildKind.gallinero, BuildKind.establo]) {
    testWidgets('${kind.name}: granjero de corral con su cofre',
        (tester) async {
      final c = await pumpPanel(tester, profile: newProfile('Ana', 'guerrero'),
          build: (v, c) => HelperPanel(view: v, controller: c));
      final b = TownBuild('r0', kind, const [TownRect(2, 2, 7, 5)],
          helper: 1, chest: const {'huevo@0': 2, 'ap_gallina_pluma_1': 1});
      c.session!.town = c.session!.town.copyWith(builds: [b]);
      c.openHelper('r0', 0);
      await tester.pump();
      await tester.pump();

      expect(find.textContaining('GRANJERO DE CORRAL 1'), findsOneWidget);
      expect(find.textContaining('PESCADOR'), findsNothing);
      expect(find.byKey(const ValueKey('helper-tab-mejoras')), findsNothing);
      expect(find.byKey(const ValueKey('helper-chest')), findsOneWidget);
      expect(find.text('TUS PRODUCTOS'), findsOneWidget);

      final (title, lines) = c.helperInfo(b, 0);
      expect(title, contains('GRANJERO DE CORRAL'));
      expect(lines.join(), isNot(contains('lago')));
      expect(tester.takeException(), isNull);
    });
  }
}
