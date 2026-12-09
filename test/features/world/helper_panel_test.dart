import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:echos_del_tiempo/features/world/presentation/panels/helper_panel.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../game_engine/session_test_helpers.dart';
import '../panel_test_harness.dart';

/// Helper screen template (farming.md § 8.8, ui_ayudantes mockup).
void main() {
  testWidgets('granjero: cabecera, semillas con detalle y tareas en tarjetas',
      (tester) async {
    final c = await pumpPanel(tester, profile: newProfile('Ana', 'guerrero'),
        build: (v, c) => HelperPanel(view: v, controller: c));
    final b = const TownBuild('h0', BuildKind.huerta, [TownRect(2, 2, 5, 4)],
        helper: 1);
    c.session!.town = c.session!.town.copyWith(builds: [b]);
    c.openHelper('h0', 0);
    await tester.pump();
    await tester.pump();

    // Cabecera común.
    expect(find.byKey(const ValueKey('helper-header')), findsOneWidget);
    expect(find.byKey(const ValueKey('helper-xp-bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('helper-blocked')), findsOneWidget);

    // SEMILLAS: dos grillas y el detalle a la derecha.
    expect(find.text('TU BOLSA'), findsOneWidget);
    expect(find.byKey(const ValueKey('helper-title-d')), findsOneWidget);
    expect(find.byKey(const ValueKey('helper-search')), findsNothing);
    final d = tester.getRect(find.byKey(const ValueKey('helper-title-d')));
    expect(tester.getRect(find.byKey(const ValueKey('helper-give-1'))).left,
        greaterThanOrEqualTo(d.left));
    expect(tester.widget<DsButton>(find.byKey(const ValueKey('helper-give-1')))
        .onPressed, isNull);

    // TAREAS: tres tarjetas en fila con lo pendiente y AHORA abajo.
    await tester.tap(find.byKey(const ValueKey('helper-tab-tareas')));
    await tester.pump();
    final rects = [
      for (final t in HelperTask.values)
        tester.getRect(find.byKey(ValueKey('helper-task-${t.name}')))
    ];
    expect(rects[0].top, rects[1].top);
    expect(rects[1].top, rects[2].top);
    expect(rects[0].left, lessThan(rects[1].left));
    expect(find.byKey(const ValueKey('helper-task-n-plantar')), findsOneWidget);
    expect(find.byKey(const ValueKey('helper-needs')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('helper-task-cosechar')));
    await tester.pump();
    expect(c.town.build('h0')!.taskMask(0) & HelperTask.cosechar.bit, 0);

    // MEJORAS: grilla con detalle; MEJORAR gris con el motivo.
    await tester.tap(find.byKey(const ValueKey('helper-tab-mejoras')));
    await tester.pump();
    expect(find.byKey(const ValueKey('helper-upgrades')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pescador: misma cabecera, mejoras y cofre con detalle',
      (tester) async {
    final c = await pumpPanel(tester, profile: newProfile('Ana', 'guerrero'),
        build: (v, c) => HelperPanel(view: v, controller: c));
    final b = const TownBuild('l0', BuildKind.lago, [TownRect(2, 2, 6, 6)],
        helper: 1, chest: {'carpa': 2});
    c.session!.town = c.session!.town.copyWith(builds: [b]);
    c.openHelper('l0', 0);
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('helper-header')), findsOneWidget);
    expect(find.byKey(const ValueKey('helper-tab-mejoras')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('helper-tab-cofre')));
    await tester.pump();
    expect(find.byKey(const ValueKey('helper-chest-title-d')), findsOneWidget);
    expect(find.byKey(const ValueKey('helper-collect')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
