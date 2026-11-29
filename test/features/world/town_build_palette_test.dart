import 'package:echos_del_tiempo/features/world/presentation/panels/town_build_palette.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_controller.dart';
import 'package:echos_del_tiempo/game_engine/data/construction_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_plan.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fishing_map_harness.dart';

void main() {
  const screen = Size(1280, 720);
  final window = find.byKey(const ValueKey('town-build-window'));
  final toggle = find.byKey(const ValueKey('town-build-toggle'));
  final cell = find.byKey(const ValueKey('town-edit-build-huerta_chica'));

  Future<FishingMapHarness> open(WidgetTester tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final h = await FishingMapHarness.pump(tester,
        profile:
            PlayerProfile(name: 'Ana', classId: 'guerrero', credits: 60000));
    expect(h.c.enterTownEdit(), isTrue);
    await h.frames(3);
    expect(window, findsNothing);
    await tester.tap(toggle);
    await h.frames(2);
    return h;
  }

  for (final size in const [screen, Size(1920, 1080)]) {
    testWidgets('CONSTRUIR: panel al costado, sin tapar el mapa, a $size',
        (tester) async {
      final h = await open(tester);
      tester.view.physicalSize = size;
      await h.frames(3);
      expect(toggle, findsNothing);
      final r = tester.getRect(window);
      expect(r.left, lessThan(20));
      expect(r.width, lessThan(size.width * 0.4));
      expect(find.byKey(const ValueKey('town-build-barrier')), findsNothing);
      expect(cell, findsOneWidget);
      expect(tester.takeException(), isNull);
      // The menu of something placed fits next to it, with no overlap.
      final l = TownPlan.landmarksOf(h.c.town).first;
      final (ox, oy) = h.c.town.origin;
      h.c.editClick(l.x + ox, l.y + oy);
      await h.frames(2);
      final menu = find.byKey(const ValueKey('town-edit-menu'));
      expect(menu, findsOneWidget);
      expect(tester.getRect(menu).left,
          greaterThan(tester.getRect(window).right));
      h.c.exitTownEdit();
      await h.frames(2);
    });
  }

  testWidgets('CONSTRUIR: un clic toma la pieza; Esc la suelta, cierra, sale',
      (tester) async {
    final h = await open(tester);
    await tester.tap(cell);
    await h.frames(2);
    expect(h.c.townEdit!.step, TownEditStep.placing);
    expect(h.c.townEdit!.placeDef, 'huerta_chica');
    expect(window, findsOneWidget, reason: 'the panel stays open');
    // Same cell again drops it.
    await tester.tap(cell);
    await h.frames(2);
    expect(h.c.townEdit!.step, TownEditStep.browse);
    await tester.tap(cell);
    await h.frames(2);
    // CERRAR keeps the piece in hand; the button opens it again.
    await tester.tap(find.byKey(const ValueKey('town-build-close')));
    await h.frames(2);
    expect(window, findsNothing);
    expect(h.c.townEdit!.step, TownEditStep.placing);
    expect(tester.getRect(toggle).left, lessThan(40));
    await tester.tap(toggle);
    await h.frames(2);

    expect(h.c.handleKey(LogicalKeyboardKey.escape), isTrue);
    await h.frames(2);
    expect(h.c.townEdit!.step, TownEditStep.browse);
    expect(h.c.townEdit!.placeDef, isNull);
    expect(window, findsOneWidget);
    // Free cursor: something placed can be picked and moved, and Esc
    // goes back with the panel still open.
    final l = TownPlan.landmarksOf(h.c.town).first;
    final (ox, oy) = h.c.town.origin;
    h.c.editClick(l.x + ox, l.y + oy);
    await h.frames(2);
    expect(h.c.townEdit!.step, TownEditStep.options);
    h.c.editStartMove();
    await h.frames(2);
    expect(window, findsOneWidget);
    expect(h.c.handleKey(LogicalKeyboardKey.escape), isTrue);
    await h.frames(2);
    expect(h.c.townEdit!.step, TownEditStep.browse);
    expect(window, findsOneWidget);

    expect(h.c.handleKey(LogicalKeyboardKey.escape), isTrue);
    await h.frames(2);
    expect(window, findsNothing);
    expect(h.c.editingTown, isTrue);
    expect(h.c.handleKey(LogicalKeyboardKey.escape), isTrue);
    await h.frames(2);
    expect(h.c.editingTown, isFalse);
  });

  testWidgets('CONSTRUIR: el hover repetido no mueve nada', (tester) async {
    final h = await open(tester);
    final rect0 = tester.getRect(cell);
    final win0 = tester.getRect(window);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    for (var i = 0; i < 5; i++) {
      await mouse.moveTo(rect0.center);
      await h.frames(2);
      expect(tester.getRect(cell), rect0);
      expect(tester.getRect(window), win0);
      await mouse.moveTo(rect0.center + const Offset(6, 6));
      await h.frames(2);
      expect(tester.getRect(cell), rect0);
      await mouse.moveTo(win0.center);
      await h.frames(2);
      expect(tester.getRect(cell), rect0);
      expect(tester.getRect(window), win0);
    }
    await mouse.moveTo(rect0.center);
    await h.frames(2);
    await tester.tap(cell, kind: PointerDeviceKind.mouse);
    await h.frames(2);
    expect(window, findsOneWidget);
    expect(tester.getRect(cell), rect0);
    h.c.exitTownEdit();
    await h.frames(2);
  });

  testWidgets('CONSTRUIR: cada pieza muestra su miniatura sin errores',
      (tester) async {
    final h = await open(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    for (final id in [for (final d in kConstructions) d.id, kFaroId]) {
      final c = find.byKey(ValueKey('town-edit-build-$id'));
      expect(c, findsOneWidget, reason: id);
      expect(
          find.descendant(
              of: c, matching: find.byKey(ValueKey('town-piece-preview-$id'))),
          findsOneWidget,
          reason: id);
      // El detalle muestra la miniatura grande de la pieza bajo el mouse
      // (afuera primero: la ficha de la casilla anterior no tapa).
      await mouse.moveTo(Offset.zero);
      await tester.pump(const Duration(seconds: 1));
      await h.frames(2);
      await mouse.moveTo(tester.getRect(c).center);
      await h.frames(2);
      final big = find.byKey(const ValueKey('town-build-detail-preview'));
      expect(big, findsOneWidget, reason: id);
      expect(
          find.descendant(
              of: big,
              matching: find.byKey(ValueKey('town-piece-preview-$id'))),
          findsOneWidget,
          reason: id);
      expect(tester.getSize(big).width, TownBuildPalette.detailPreview);
      expect(tester.takeException(), isNull, reason: id);
    }
    h.c.exitTownEdit();
    await h.frames(2);
  });

  final name = find.byKey(const ValueKey('town-build-detail-name'));
  String shownName(WidgetTester t) => t.widget<Text>(name).data!;

  testWidgets('CONSTRUIR: el detalle elegido no sigue al hover',
      (tester) async {
    final h = await open(tester);
    await tester.tap(cell);
    await h.frames(2);
    final chosen = shownName(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    final other = find.byKey(const ValueKey('town-edit-build-$kFaroId'));
    await mouse.moveTo(tester.getRect(other).center);
    await h.frames(2);
    expect(shownName(tester), chosen);
    // Ir a la barra del detalle tampoco lo cambia.
    await mouse.moveTo(tester
            .getRect(find.byKey(const ValueKey('town-build-pane')))
            .centerRight -
        const Offset(4, 0));
    await h.frames(2);
    expect(shownName(tester), chosen);
    expect(window, findsOneWidget);
    h.c.exitTownEdit();
    await h.frames(2);
  });

  testWidgets('CONSTRUIR: sin oro no se toma y la ficha dice el motivo',
      (tester) async {
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final h = await FishingMapHarness.pump(tester,
        profile: PlayerProfile(name: 'Ana', classId: 'guerrero', credits: 0));
    expect(h.c.enterTownEdit(), isTrue);
    await h.frames(3);
    h.c.setBuildOpen(true);
    await h.frames(2);
    await tester.tap(find.byKey(const ValueKey('town-edit-build-$kFaroId')));
    await h.frames(2);
    expect(find.byKey(const ValueKey('town-build-why')), findsOneWidget);
    expect(window, findsOneWidget);
    expect(h.c.townEdit!.step, isNot(TownEditStep.placing));
    h.c.exitTownEdit();
    await h.frames(2);
  });

  for (final size in const [Size(1280, 720), Size(1920, 1080)]) {
    testWidgets('CONSTRUIR: el detalle entra sin scroll a $size',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final h = await FishingMapHarness.pump(tester,
          profile: PlayerProfile(name: 'Ana', classId: 'guerrero', credits: 0));
      expect(h.c.enterTownEdit(), isTrue);
      h.c.setBuildOpen(true);
      await h.frames(3);
      for (final id in [for (final d in kConstructions) d.id, kFaroId]) {
        await tester.tap(find.byKey(ValueKey('town-edit-build-$id')));
        await h.frames(2);
        final body = find.descendant(
            of: find.byKey(const ValueKey('town-build-pane')),
            matching: find.byType(Scrollable));
        final pos = tester.state<ScrollableState>(body.first).position;
        expect(pos.maxScrollExtent, 0, reason: id);
        expect(tester.takeException(), isNull, reason: id);
      }
      h.c.exitTownEdit();
      await h.frames(2);
    });
  }
}
