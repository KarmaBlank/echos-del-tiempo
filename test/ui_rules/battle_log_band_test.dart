// v0.49.89: the combat log band (round label + turn timer) has its own
// row: the label never touches the arena and the timer glyphs are never
// clipped, at 720p and 1080p with every text size.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ui_rules_harness.dart';

void main() {
  for (final w in ruleWindows.take(2)) {
    for (final t in ruleTextSizes) {
      testWidgets(
          'banda del log de combate ${w.height.toInt()}p ${(t.factor * 100).round()} %',
          (tester) async {
        await pumpRuleScreen(tester, RuleScreen.combat, window: w, text: t);
        expect(tester.takeException(), isNull);
        final log = find.byKey(const ValueKey('battle-log-band-text'));
        final timer = find.byKey(const ValueKey('battle-turn-timer'));
        expect(log, findsOneWidget);
        expect(timer, findsOneWidget);
        final band = tester.getRect(
            find.ancestor(of: log, matching: find.byType(Positioned)).first);
        bool inside(Rect outer, Rect r) =>
            r.top >= outer.top - 0.5 &&
            r.bottom <= outer.bottom + 0.5 &&
            r.left >= outer.left - 0.5 &&
            r.right <= outer.right + 0.5;
        final logRect = tester.getRect(log);
        expect(inside(band, logRect), isTrue,
            reason: 'log $logRect fuera de la banda $band');
        final box = tester.getRect(
            find.ancestor(of: timer, matching: find.byType(Container)).first);
        final timerRect = tester.getRect(timer);
        expect(inside(box, timerRect), isTrue,
            reason: 'reloj $timerRect cortado en $box');
        expect(inside(band, box), isTrue,
            reason: 'caja del reloj $box fuera de la banda $band');
      });
    }
  }
}
