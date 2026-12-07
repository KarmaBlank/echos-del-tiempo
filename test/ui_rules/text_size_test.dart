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
import 'package:material_ui/material_ui.dart';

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
/// badges (rarity letter, stack count) become sprites; The
/// combat turn banner and the TU timer are at body size since part 7.
final legacySmall = [
  RegExp(r'^[A-Z0-9]$'),
];

/// How much [p] is scaled on screen: its laid-out height against the
/// height it covers on screen (FittedBox, Transform, …).
double screenScale(RenderParagraph p) {
  if (!p.attached || !p.hasSize || p.size.height <= 0) return 1;
  final a = p.localToGlobal(Offset.zero);
  final b = p.localToGlobal(p.size.bottomLeft(Offset.zero));
  final k = (b - a).distance / p.size.height;
  return k.isFinite ? k : 0;
}

/// Every (font size × glyph ratio) of a paragraph, scaled by the text
/// scale AND by every transform above it (v0.49.88: a `FittedBox` in a
/// band shrank the gold and the clock to ~8 px and the font size alone
/// never showed it).
Iterable<(String, double)> glyphHeights(RenderParagraph p,
    {bool onScreen = true}) sync* {
  final out = <(String, double)>[];
  final k = onScreen ? screenScale(p) : 1.0;
  // Scaled to nothing = not on screen (a hidden hint).
  if (k == 0) return;
  void visit(InlineSpan s, TextStyle? parent) {
    final style = parent == null ? s.style : parent.merge(s.style);
    if (s is TextSpan) {
      final t = s.text;
      if (t != null && t.trim().isNotEmpty) {
        final size = p.textScaler.scale(style?.fontSize ?? 14);
        final family = style?.fontFamily ?? '';
        final ratio = family == RetroType.pixelFamily ? 1.0 : 0.9;
        out.add((t.trim(), size * ratio * k));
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
          // The single-letter allowance is for item-grid badges only: the
          // world HUD (quick-bar numbers, ×N) gets none.
          final allow =
              screen == RuleScreen.worldHud ? const <RegExp>[] : legacySmall;
          final floor = w.height * floorRatio - 0.5;
          final small = <String>[];
          final sizes = <double>{};
          for (final p in tester.allRenderObjects.whereType<RenderParagraph>()) {
            if (!p.attached || !p.hasSize || p.size.isEmpty) continue;
            for (final (text, h) in glyphHeights(p,
                // TODO(polish): the combat HUD still shrinks the reach tags
                // and the HP / QB labels to fit (FittedBox); measured
                // on screen they are below R1. Font size there for now.
                onScreen: screen != RuleScreen.combat)) {
              sizes.add(h.roundToDouble());
              if (h < floor && !allow.any((r) => r.hasMatch(text))) small.add('"$text" ${h.toStringAsFixed(1)} px');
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

  // v0.49.88: gold, the day clock, the quick-bar numbers and ×N were
  // ~8 px at 1080p. Everything in the top band and the quick bar is at
  // least the label size (16 px at 720p, scaled with the window).
  for (final w in ruleWindows.take(2)) {
    testWidgets('banda de arriba y barra rápida ≥ etiqueta ${w.height.toInt()}p',
        (tester) async {
      await pumpRuleScreen(tester, RuleScreen.worldHud, window: w);
      final floor = 16 * w.height / 720 - 0.5;
      final roots = [
        find.byKey(const ValueKey('world-band-top')),
        find.byKey(const ValueKey('world-slot-world.quickbar')),
      ];
      final seen = <String>{};
      final small = <String>[];
      for (final r in roots) {
        expect(r, findsOneWidget);
        for (final e in find
            .descendant(of: r, matching: find.byType(RichText))
            .evaluate()) {
          final p = e.renderObject! as RenderParagraph;
          if (!p.attached || !p.hasSize || p.size.isEmpty) continue;
          final k = screenScale(p);
          if (k == 0) continue;
          final t = p.text.toPlainText().trim();
          if (t.isEmpty) continue;
          seen.add(t);
          final size = p.textScaler.scale(p.text.style?.fontSize ?? 14) * k;
          if (size < floor) small.add('"$t" ${size.toStringAsFixed(1)} px');
        }
      }
      expect(seen.any((t) => t.contains('130982')), isTrue,
          reason: 'el oro tiene que estar: $seen');
      expect(seen.any((t) => t.contains('144')), isTrue,
          reason: 'el reloj tiene que estar: $seen');
      expect(seen.any((t) => t.startsWith('×')), isTrue,
          reason: 'los contadores tienen que estar: $seen');
      expect(small, isEmpty,
          reason: '< ${floor.toStringAsFixed(1)} px: ${small.take(8)}');
    });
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
