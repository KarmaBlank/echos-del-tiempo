import 'dart:math' as math;

import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:echos_del_tiempo/app/theme/retro_hover_card.dart';
import 'package:echos_del_tiempo/features/inventory/domain/item_text.dart';
import 'package:echos_del_tiempo/features/world/presentation/panels/character_panel.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_view.dart';
import 'package:echos_del_tiempo/game_engine/rules/inventory_rules.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/text_size_test.dart' show legendWand;
import '../../game_engine/session_test_helpers.dart';
import '../panel_test_harness.dart';
import 'loot_fixtures.dart';

/// v0.9.11: filas de menú como botones (ui_style.md § "Filas de menú") y
/// tooltips que scrollean en vez de achicar la letra (§ "Tooltips
/// cortos").
void main() {
  testWidgets(
      'menú: filas DsListRow (fondo con hover), desactivadas atenuadas; '
      'nombres repetidos con clase y nivel', (tester) async {
    final c = await pumpPanel(tester, profile: lootWarrior(), build: (v, c) {
      var s = v.session;
      s = c.engine.addPlayer(s, 'p8', newProfile('Héroe', 'maga'))!.state;
      s = c.engine.addPlayer(s, 'p9', newProfile('Héroe', 'guerrero'))!.state;
      return CharacterPanel(
          view: SessionView(session: s, localId: v.localId, map: v.map),
          controller: c,
          initialTab: CharacterTab.inventory);
    });
    final p = c.view!.me!.profile;
    final i = InventoryRules.layout(p).cells.indexOf('e1');
    await tester.tap(find.byKey(ValueKey('inv-cell-$i')),
        buttons: kSecondaryButton);
    await tester.pump();
    expect(find.byKey(const ValueKey('inv-ctx-menu')), findsOneWidget);

    // Fila del sistema de diseño (design_system.md § 5): sin borde en
    // normal; el fondo aparece con hover.
    DsListRow row(String key) => tester.widget<DsListRow>(find.descendant(
        of: find.byKey(ValueKey(key)), matching: find.byType(DsListRow)));
    BoxDecoration deco(String key) => tester
        .widget<Container>(find
            .descendant(
                of: find.byKey(ValueKey(key)),
                matching: find.byWidgetPredicate(
                    (w) => w is Container && w.decoration is BoxDecoration))
            .first)
        .decoration! as BoxDecoration;
    expect(row('inv-compare').enabled, isTrue);
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('inv-compare')),
            matching: find.byKey(const ValueKey('menu-row-on'))),
        findsOneWidget);
    final on = deco('inv-compare');
    expect(on.color, Colors.transparent);
    expect(tester.getSize(find.byKey(const ValueKey('inv-compare'))).height,
        greaterThanOrEqualTo(16 + 10));
    // Hover: aparece el fondo.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse
        .moveTo(tester.getCenter(find.byKey(const ValueKey('inv-compare'))));
    await tester.pump();
    await tester.pump();
    expect(deco('inv-compare').color, isNot(on.color));
    await mouse.removePointer();

    // Nombres repetidos: con clase y nivel.
    final labels = [
      for (final r in tester.widgetList<DsListRow>(find.byType(DsListRow)))
        if (r.title.startsWith('Dar a')) r.title
    ];
    expect(labels, hasLength(2));
    expect(labels.toSet(), hasLength(2));
    expect(labels.first, matches(RegExp(r'Dar a Héroe \(.+, Nv \d+\)')));
    // Encabezado no clickeable.
    expect(find.byKey(const ValueKey('inv-ctx-title')), findsOneWidget);
  });

  testWidgets('menú: la desactivada atenuada, sin acción', (tester) async {
    await pumpPanel(tester,
        profile: lootWarrior(),
        build: (v, c) => CharacterPanel(
            view: v, controller: c, initialTab: CharacterTab.inventory));
    await tester.tap(find.byKey(const ValueKey('inv-equipped')),
        buttons: kSecondaryButton);
    await tester.pump();
    expect(
        find.descendant(
            of: find.byKey(const ValueKey('inv-salvage')),
            matching: find.byKey(const ValueKey('menu-row-off'))),
        findsOneWidget);
    final off = tester.widget<DsListRow>(find.descendant(
        of: find.byKey(const ValueKey('inv-salvage')),
        matching: find.byType(DsListRow)));
    expect(off.enabled, isFalse);
    expect(off.onTap, isNull);
  });

  test('desarmar sin materiales seguros: texto claro', () {
    expect(gainsText(), 'sin materiales');
    expect(gainsText(chances: ['Núcleo']), 'puede salir: Núcleo');
  });

  testWidgets('todo desplegado: misma letra, alto máximo y scroll',
      (tester) async {
    final c = await pumpPanel(tester,
        profile: lootWarrior(extra: [legendWand]),
        build: (v, c) => CharacterPanel(
            view: v, controller: c, initialTab: CharacterTab.inventory));
    // Pantalla baja: con todo desplegado no entra.
    tester.view.physicalSize =
        const Size(1280, 240) * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();
    final p = c.view!.me!.profile;
    final i = InventoryRules.layout(p).cells.indexOf('lw');
    final cell = find.byKey(ValueKey('inv-cell-$i'));
    await tester.ensureVisible(cell);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(cell));
    await tester.pump();
    double fontOf() => tester
        .renderObject<RenderParagraph>(find
            .descendant(
                of: find.byKey(const ValueKey('inv-cmp-tip')),
                matching: find.byType(RichText))
            .first)
        .text
        .style!
        .fontSize!;
    double scale() {
      final t = tester.getSize(find.byKey(const ValueKey('inv-cmp-tip')));
      final r = tester
          .renderObject<RenderBox>(find.byKey(const ValueKey('inv-cmp-tip')));
      return r.localToGlobal(Offset(t.width, 0)).dx -
          r.localToGlobal(Offset.zero).dx;
    }

    final f0 = fontOf();
    final w0 = scale() /
        tester.getSize(find.byKey(const ValueKey('inv-cmp-tip'))).width;
    // Fijar en la caja y desplegar todo (también los sub-plegables).
    // v0.9.13: se fija con clic sobre la casilla.
    await mouse.down(tester.getCenter(cell));
    await mouse.up();
    await tester.pump();
    for (var round = 0; round < 3; round++) {
      final heads = find.byWidgetPredicate((w) =>
          w is GestureDetector &&
          w.key is ValueKey<String> &&
          (w.key as ValueKey<String>).value.startsWith('tip-fold-') &&
          !(w.key as ValueKey<String>).value.startsWith('tip-fold-body'));
      for (final e in heads.evaluate().toList()) {
        // Un plegable abierto rearma los de abajo.
        if (!e.mounted) continue;
        final f = find.byKey(e.widget.key!);
        if (f.evaluate().isEmpty) continue;
        await tester.ensureVisible(f);
        await tester.pump();
        await tester.tap(f, warnIfMissed: false);
        await tester.pump();
      }
    }
    expect(fontOf(), f0, reason: 'la letra no se achica');
    final w1 = scale() /
        tester.getSize(find.byKey(const ValueKey('inv-cmp-tip'))).width;
    expect(w1, closeTo(w0, 1e-6), reason: 'sin escalado');
    // La caja entra en la pantalla y scrollea.
    final box = tester.getRect(find.byKey(const ValueKey('retro-tip-scroll')));
    expect(box.bottom, lessThanOrEqualTo(240));
    expect(box.top, greaterThanOrEqualTo(0));
    final pos = tester
        .state<ScrollableState>(find.descendant(
            of: find.byKey(const ValueKey('retro-tip-scroll')),
            matching: find.byType(Scrollable)))
        .position;
    // v0.13.4: la ayuda va en el pie fijo (fuera del scroll); si todo
    // entra en el alto no hace falta scrollear, y si no entra, scrollea.
    final content = tester.getSize(find.byKey(const ValueKey('inv-cmp-tip')));
    expect(pos.maxScrollExtent,
        closeTo(math.max(0, content.height - pos.viewportDimension), 1),
        reason: 'scrolleable');
    expect(RetroHoverCard.anyShowing, isTrue);
    await mouse.removePointer();
  });
}
