// Guard of the main panels (v0.49.88): every panel at 1920×1080 and
// 1280×720, real fonts and sprites. Fails if
// - a button or a bordered box is cut by a clip of its parent (scroll
//   viewports excepted: there, rows scroll in and out);
// - a filter bar ([DsFilterBar]) takes more than one row;
// - a scrollable area is shorter than 3 lines of text.
import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:echos_del_tiempo/features/combat/presentation/game_sprites.dart';
import 'package:echos_del_tiempo/features/combat/presentation/sprite_catalog.dart';
import 'package:echos_del_tiempo/features/world/presentation/panels/character_panel.dart';
import 'package:echos_del_tiempo/app/theme/retro_type.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../features/inventory/loot_fixtures.dart';
import '../features/panel_test_harness.dart';

GameSprites? _sprites;

Future<GameSprites?> _load(WidgetTester t) async =>
    _sprites ??= await t.runAsync(() async {
      final cat = await SpriteCatalog.load();
      await cat.loadProcedural();
      return GameSprites.load(cat);
    });

/// A main panel: its tab, plus what to tap after (a sub-filter).
typedef _Panel = (String, CharacterTab, String?);

const _panels = <_Panel>[
  ('EQUIPO', CharacterTab.inventory, null),
  ('ATRIBUTOS', CharacterTab.attributes, null),
  ('ÁRBOL', CharacterTab.tree, null),
  ('ÁRBOL › ULT', CharacterTab.tree, 'tree-filter-ult'),
  ('OFICIOS', CharacterTab.oficios, null),
  ('BUILD', CharacterTab.build, null),
  ('FILTRO', CharacterTab.filter, null),
  ('BESTIARIO', CharacterTab.bestiary, null),
  ('HAZAÑAS', CharacterTab.achievements, null),
];

/// The clip rect (global) [r] lives in, from clipping ancestors that are
/// not scroll viewports.
Rect? _clipOf(RenderObject o) {
  Rect? clip;
  for (var p = o.parent; p != null; p = p.parent) {
    if (p is RenderAbstractViewport) return clip; // scrolled content: its own
    final clips = p is RenderClipRect ||
        p is RenderClipRRect ||
        p is RenderClipPath ||
        (p is RenderFlex && p.clipBehavior != Clip.none) ||
        (p is RenderStack && p.clipBehavior != Clip.none);
    if (clips && p is RenderBox && p.hasSize) {
      final g = p.localToGlobal(Offset.zero) & p.size;
      clip = clip == null ? g : clip.intersect(g);
    }
  }
  return clip;
}

Rect _rectOf(RenderBox b) => b.localToGlobal(Offset.zero) & b.size;

List<String> clippedButtons(WidgetTester t) {
  final out = <String>[];
  void check(Element e, String what) {
    final b = e.renderObject;
    if (b is! RenderBox || !b.attached || !b.hasSize || b.size.isEmpty) return;
    final r = _rectOf(b);
    final c = _clipOf(b);
    if (c == null) return;
    // Wholly outside = scrolled/hidden; partly = cut.
    if (!c.overlaps(r)) return;
    final i = c.intersect(r);
    if ((i.width - r.width).abs() > 1 || (i.height - r.height).abs() > 1) {
      out.add('$what ${e.widget.key ?? ''} $r in $c');
    }
  }

  for (final e in find.byWidgetPredicate((w) => w is ButtonStyleButton).evaluate()) {
    final label = find
        .descendant(of: find.byWidget(e.widget), matching: find.byType(RichText))
        .evaluate()
        .map((x) => (x.widget as RichText).text.toPlainText())
        .join(' ');
    check(e, 'botón "$label"');
  }
  for (final e in find
      .byWidgetPredicate((w) =>
          (w is DecoratedBox && w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).border != null) ||
          (w is Container && w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).border != null))
      .evaluate()) {
    check(e, 'borde ${e.widget.runtimeType}');
  }
  return out;
}

List<String> wrappedFilterBars(WidgetTester t) {
  final out = <String>[];
  for (final e in find.byType(DsFilterBar).evaluate()) {
    final tops = <double>{};
    void visit(Element x) {
      final ro = x.renderObject;
      if (ro is RenderWrap) {
        var c = ro.firstChild;
        while (c != null) {
          final pd = c.parentData! as WrapParentData;
          tops.add((pd.offset.dy + c.size.height / 2).roundToDouble());
          c = pd.nextSibling;
        }
        return;
      }
      x.visitChildren(visit);
    }

    e.visitChildren(visit);
    if (tops.length > 1) out.add('${e.widget.key}: ${tops.length} filas');
  }
  return out;
}

List<String> shortScrolls(WidgetTester t, double line) {
  final out = <String>[];
  for (final e in find.byType(Scrollable).evaluate()) {
    final s = e.widget as Scrollable;
    if (s.axisDirection != AxisDirection.down) continue;
    final b = e.renderObject;
    if (b is! RenderBox || !b.attached || !b.hasSize || b.size.isEmpty) continue;
    final pos = (e as StatefulElement).state as ScrollableState;
    // Nothing to scroll: it is just a box.
    if (!pos.position.hasContentDimensions ||
        pos.position.maxScrollExtent <= 0) {
      continue;
    }
    if (b.size.height < 3 * line - 0.5) {
      out.add('${e.widget.key ?? s.restorationId ?? ''} '
          '${_rectOf(b)} < ${(3 * line).toStringAsFixed(0)}');
    }
  }
  return out;
}

void main() {
  for (final w in const [Size(1920, 1080), Size(1280, 720)]) {
    for (final (name, tab, tap) in _panels) {
      testWidgets('guardia $name ${w.height.toInt()}p', (t) async {
        final sprites = await _load(t);
        await pumpPanel(t,
            profile: lootWarrior(),
            sprites: sprites,
            build: (v, c) =>
                CharacterPanel(view: v, controller: c, initialTab: tab));
        t.view.physicalSize = w;
        await t.pump();
        if (tap != null) {
          await t.tap(find.byKey(ValueKey(tap)));
          await t.pump();
        }
        await t.pump();
        await t.pump();
        expect(t.takeException(), isNull);
        final ctx = t.element(find.byType(CharacterPanel));
        final line = MediaQuery.textScalerOf(ctx).scale(RetroType.body) *
            RetroType.line;
        final problems = [
          ...clippedButtons(t),
          ...wrappedFilterBars(t),
          ...shortScrolls(t, line),
        ];
        expect(problems, isEmpty, reason: problems.take(12).join('\n'));
      });
    }
  }
}
