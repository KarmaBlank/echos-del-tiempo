import 'package:echos_del_tiempo/features/world/presentation/panels/helper_panel.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/mining_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../game_engine/session_test_helpers.dart';
import '../panel_test_harness.dart';

/// Town helpers and signs are only found on the town map: the mines share
/// its coordinates (farming.md § 8.1).
void main() {
  testWidgets('en la mina no hay ayudantes ni carteles del pueblo',
      (tester) async {
    final c = await pumpPanel(tester,
        profile: newProfile('Ana', 'guerrero'),
        build: (v, c) => HelperPanel(view: v, controller: c));
    final s = c.session!;
    final lake = s.town.builds.firstWhere((b) => b.kind == BuildKind.lago);
    s.town = s.town.withBuild(lake.copyWith(helper: 2));
    final b = c.town.build(lake.id)!;
    final pos = TownRules.helperPos(c.town, b, 1, s.time);
    final (hx, hy) = ((pos.x / 16).floor(), ((pos.y - 4) / 16).floor());
    (int, int)? sign;
    for (var y = 0; y < 40 && sign == null; y++) {
      for (var x = 0; x < 60 && sign == null; x++) {
        if (TownRules.buildAtSign(c.town, x, y) != null) sign = (x, y);
      }
    }

    final hover = c.helperAt(hx, hy);
    expect(hover, isNotNull);
    expect(c.signAt(sign!.$1, sign.$2), isNotNull);
    c.hoverHelper = hover;
    expect(c.hoverHelper, isNotNull);

    for (final place in [MiningRules.placeOf('bosque', 0), 'bosque']) {
      s.place = place;
      expect(c.helperAt(hx, hy), isNull, reason: place);
      expect(c.signAt(sign.$1, sign.$2), isNull, reason: place);
      // The mouse did not move: the old tooltip must not stay.
      expect(c.hoverHelper, isNull, reason: place);
    }
    s.place = null;
  });
}
