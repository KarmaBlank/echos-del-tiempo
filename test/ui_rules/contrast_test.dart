// R4–R6 (docs/specs/ui_visual_rules.md § 2): every text colour of the
// design system, plus rarity and element colours, over every surface
// where text goes, in every interface theme.
//
// - R4: normal text ≥ 4.5:1.
// - R5: disabled text ≥ 3:1 (blue and dark).
// - R6: high contrast ≥ 7:1. Written exception: disabled text in high
//   contrast asks 4.5:1 (a grey at 7:1 on black reads as enabled).
import 'package:echos_del_tiempo/app/design/ds_tokens.dart';
import 'package:echos_del_tiempo/app/theme/ui_theme.dart';
import 'package:echos_del_tiempo/app/theme/vision_palette.dart';
import 'package:echos_del_tiempo/core/procedural/weapon_look.dart';
import 'package:echos_del_tiempo/game_engine/models/elements.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return ((la > lb ? la : lb) + 0.05) / ((la > lb ? lb : la) + 0.05);
}

const surfaces = [UiSlot.bg, UiSlot.panel, UiSlot.input, UiSlot.button];

/// Legacy pairs below the bar (`theme/colour/surface`). Empty today: every
/// pair passes. A new entry needs a TODO naming the part that fixes it.
const legacy = <String>{};

void main() {
  tearDown(UiTheme.reset);

  for (final t in InterfaceTheme.values) {
    final hc = t == InterfaceTheme.highContrast;
    final bar = hc ? 7.0 : 4.5;
    final under = <String>[];
    void check(String name, Color fg, double min) {
      for (final s in surfaces) {
        final c = contrast(fg, UiTheme.inTheme(t, s));
        final key = '${t.name}/$name/${s.name}';
        if (c < min && !legacy.contains(key)) {
          under.add('$key ${c.toStringAsFixed(2)}');
        }
      }
    }

    test('R4/R6 roles de texto · ${t.name}', () {
      under.clear();
      for (final r in DsTextRole.values) {
        check(r.name, DsTextColor.inTheme(t, r), bar);
      }
      expect(under, isEmpty);
    });

    test('R5/R6 deshabilitado · ${t.name}', () {
      under.clear();
      // R6 exception: disabled in high contrast asks 4.5:1.
      check('disabled', Color(DsColors.disabledHex[t]!), hc ? 4.5 : 3.0);
      expect(under, isEmpty);
    });

    test('R4/R6 rarezas y elementos · ${t.name}', () {
      UiTheme.kind = t;
      under.clear();
      // Rarity and element colours go on cells, panels and the backdrop,
      // never on a button face; large text (R5) is enough for elements,
      // which only paint icons and the big damage numbers.
      final cellSurfaces = surfaces.where((s) => s != UiSlot.button);
      for (final r in const [
        VisionSlot.magic,
        VisionSlot.rare,
        VisionSlot.epic,
        VisionSlot.legendary,
      ]) {
        for (final s in cellSurfaces) {
          final c = contrast(VisionColor(r), UiTheme.inTheme(t, s));
          if (c < bar) under.add('${r.name}/${s.name} ${c.toStringAsFixed(2)}');
        }
      }
      for (final e in GameElement.values) {
        for (final s in cellSurfaces) {
          final c = contrast(elementColor(e), UiTheme.inTheme(t, s));
          if (c < (hc ? bar : 3.0)) under.add('${e.name}/${s.name} ${c.toStringAsFixed(2)}');
        }
      }
      expect(under, isEmpty);
    });
  }
}
