// R14 (docs/specs/ui_visual_rules.md § 3): every button and clickable
// cell of the rule screens measures ≥ 24×24 px at 720p.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'ui_rules_harness.dart';

const minSide = 24.0;

bool clickable(Widget w) => switch (w) {
      ButtonStyleButton(:final onPressed) => onPressed != null,
      IconButton(:final onPressed) => onPressed != null,
      InkWell(:final onTap) => onTap != null,
      GestureDetector(:final onTap) => onTap != null,
      _ => false,
    };

void main() {
  for (final screen in RuleScreen.values) {
    for (final text in [ruleTextSizes.first, ruleTextSizes.last]) {
      testWidgets('R14 ${screen.name} ${(text.factor * 100).round()} %',
          (tester) async {
        await pumpRuleScreen(tester, screen, text: text);
        expect(find.byWidgetPredicate(clickable), findsWidgets);
        final small = <String>[];
        for (final e in find.byWidgetPredicate(clickable).evaluate()) {
          final box = e.renderObject;
          if (box is! RenderBox || !box.attached || !box.hasSize) continue;
          final s = box.size;
          if (s.isEmpty) continue; // off-stage
          if (s.width < minSide || s.height < minSide) {
            small.add('${e.widget.runtimeType} ${e.widget.key} '
                '${s.width.toStringAsFixed(0)}×${s.height.toStringAsFixed(0)}');
          }
        }
        expect(small, isEmpty, reason: 'R14: < 24×24');
      });
    }
  }
}
