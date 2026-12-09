// The side band (ui_reform.md § 4.2, v0.49.88): party, minimap and
// objectives, one under the other, in town too.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui_rules/ui_rules_harness.dart';

void main() {
  for (final w in const [Size(1280, 720), Size(1920, 1080)]) {
    testWidgets('pueblo ${w.height.toInt()}p: grupo, minimapa y objetivos',
        (tester) async {
      await pumpRuleScreen(tester, RuleScreen.worldHud, window: w);
      Rect at(String id) =>
          tester.getRect(find.byKey(ValueKey('world-slot-world.$id')));
      final party = at('party'), map = at('minimap'), goals = at('objectives');
      for (final r in [party, map, goals]) {
        expect(r.height, greaterThan(20), reason: '$r');
      }
      expect(map.top, greaterThanOrEqualTo(party.bottom));
      expect(goals.top, greaterThanOrEqualTo(map.bottom));
      // New character: the first-dungeon guide instead of "nothing
      // tracked" (onboarding_guide.md § 3).
      expect(find.byKey(const ValueKey('hud-guide')), findsOneWidget);
    });
  }
}
