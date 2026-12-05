// R1–R3 (docs/specs/ui_visual_rules.md § 1): every paragraph of the
// inventory, PERSONAJE · ATRIBUTOS and the combat HUD, at 720p / 1080p /
// 1440p × text 100 / 150 / 200 %.
//
// - R1: the glyph height (ascender to descender: 0.9 em in VT323 and
//   Atkinson, 1 em in Press Start 2P) is ≥ 1.67 % of the window height.
// - R2: every scale renders without overflow and text grows with it.
// - R3: at most [maxSizes] distinct sizes per screen.
import 'package:echos_del_tiempo/app/theme/retro_type.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ui_rules_harness.dart';

/// R1: glyph height / window height.
const floorRatio = 0.0167;

/// R3: the four sizes of the scale (detail, body, subtitle, title)…
const maxSizes = 4;

/// …plus the legacy sizes still on screen. TODO(ui-reform parts 5-7):
/// the display numbers of the combat HUD and the item-grid counters move
/// to the 4-size scale with the new frame; then this goes to 0.
const legacyExtraSizes = 3;

/// Legacy texts below the R1 floor. TODO(ui-reform part 5): the item-grid
/// badges (rarity letter, stack count) become sprites; TODO(ui-reform
/// part 6): the combat turn banner and the TU timer move to the new
/// combat frame at body size. Then this list goes empty.
final legacySmall = [
  RegExp(r'^[A-Z0-9]$'),
  RegExp(r'^Turno de '),
  RegExp(r'^TU \d+s$'),
];

/// Every (font size × glyph ratio) of a paragraph, scaled.
Iterable<(String, double)> glyphHeights(RenderParagraph p) sync* {
  final out = <(String, double)>[];
  void visit(InlineSpan s, TextStyle? parent) {
    final style = parent == null ? s.style : parent.merge(s.style);
    if (s is TextSpan) {
      final t = s.text;
      if (t != null && t.trim().isNotEmpty) {
        final size = p.textScaler.scale(style?.fontSize ?? 14);
        final family = style?.fontFamily ?? '';
        final ratio = family == RetroType.pixelFamily ? 1.0 : 0.9;
        out.add((t.trim(), size * ratio));
      }
      for (final c in s.children ?? const <InlineSpan>[]) {
        visit(c, style);
      }
    }
  }

  visit(p.text, null);
  yield* out;
}

void main() {
  for (final screen in RuleScreen.values) {
    for (final w in ruleWindows) {
      for (final t in ruleTextSizes) {
        testWidgets(
            'R1-R3 ${screen.name} ${w.height.toInt()}p ${(t.factor * 100).round()} %',
            (tester) async {
          await pumpRuleScreen(tester, screen, window: w, text: t);
          expect(tester.takeException(), isNull, reason: 'R2: sin desbordes');
          final floor = w.height * floorRatio - 0.5;
          final small = <String>[];
          final sizes = <double>{};
          for (final p in tester.allRenderObjects.whereType<RenderParagraph>()) {
            if (!p.attached || !p.hasSize || p.size.isEmpty) continue;
            for (final (text, h) in glyphHeights(p)) {
              sizes.add(h.roundToDouble());
              if (h < floor && !legacySmall.any((r) => r.hasMatch(text))) small.add('"$text" ${h.toStringAsFixed(1)} px');
            }
          }
          expect(small, isEmpty,
              reason: 'R1: < ${floor.toStringAsFixed(1)} px: ${small.take(8)}');
          expect(sizes.length, lessThanOrEqualTo(maxSizes + legacyExtraSizes),
              reason: 'R3: tamaños ${sizes.toList()..sort()}');
        });
      }
    }
  }

  testWidgets('R2: el texto crece con la escala (100 → 200 %)',
      (tester) async {
    double biggest() => tester.allRenderObjects
        .whereType<RenderParagraph>()
        .expand(glyphHeights)
        .map((e) => e.$2)
        .fold(0.0, (a, b) => a > b ? a : b);
    await pumpRuleScreen(tester, RuleScreen.attributes);
    final normal = biggest();
    await pumpRuleScreen(tester, RuleScreen.attributes,
        text: ruleTextSizes.last);
    expect(biggest(), greaterThan(normal));
  });
}
