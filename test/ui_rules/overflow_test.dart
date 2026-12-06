// R12–R13 (docs/specs/ui_visual_rules.md § 3): the rule screens with a
// long player name, in every language, at 720p with text 100 % and 200 %.
//
// - R13: no layout overflow (no yellow-and-black stripes).
// - R12: a text that does not fit ends in "…" (never clipped or faded).
import 'package:echos_del_tiempo/core/i18n/locale_id.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ui_rules_harness.dart';

/// The longest name the profile screen accepts, with wide letters.
const longName = 'MMMMWWWWMMMMWWWWMMMM';

/// Legacy clipped texts. TODO(ui-reform part 5): none known today; an
/// entry here needs the part that fixes it.
const legacyClipped = <String>{};

void main() {
  for (final screen in RuleScreen.values) {
    for (final locale in LocaleId.values) {
      for (final text in [ruleTextSizes.first, ruleTextSizes.last]) {
        testWidgets(
            'R12-R13 ${screen.name} ${locale.name} ${(text.factor * 100).round()} %',
            (tester) async {
          await pumpRuleScreen(tester, screen,
              text: text, locale: locale, name: longName);
          expect(tester.takeException(), isNull, reason: 'R13: sin desbordes');
          final clipped = <String>[];
          for (final p in tester.allRenderObjects.whereType<RenderParagraph>()) {
            if (!p.attached || !p.hasSize) continue;
            if (p.didExceedMaxLines &&
                p.overflow != TextOverflow.ellipsis &&
                !legacyClipped.contains(p.text.toPlainText())) {
              clipped.add(p.text.toPlainText());
            }
          }
          expect(clipped, isEmpty, reason: 'R12: cortado sin "…"');
        });
      }
    }
  }
}
