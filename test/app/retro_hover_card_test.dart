import 'package:echos_del_tiempo/app/theme/panel_frame.dart';
import 'package:echos_del_tiempo/app/theme/retro_hover_card.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Tooltips v0.9.7 (docs/specs/ui_style.md § "Tooltips"): uno solo a la
// vez, se cierran al cambiar de pantalla y los cortos se pliegan.

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: child));

Widget _tip(String text, String msg, {int? foldAfter}) => RetroTooltip(
    message: msg,
    foldAfter: foldAfter,
    child: SizedBox(width: 120, height: 40, child: Text(text)));

void main() {
  testWidgets('cambia la pantalla con el mouse quieto: queda una sola caja',
      (tester) async {
    await tester.pumpWidget(_app(Center(child: _tip('A', 'tip A'))));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.text('A')));
    await tester.pump();
    expect(find.text('tip A'), findsOneWidget);
    // Otra pantalla con un objetivo justo debajo del mouse, y la vieja
    // todavía montada (p. ej. una ruta tapada a medias).
    await tester.pumpWidget(_app(Stack(children: [
      Center(child: _tip('A', 'tip A')),
      Center(child: _tip('B', 'tip B')),
    ])));
    await tester.pump();
    await mouse.moveTo(tester.getCenter(find.text('B')) + const Offset(1, 0));
    await tester.pump();
    expect(find.text('tip B'), findsOneWidget);
    expect(find.text('tip A'), findsNothing, reason: 'una sola a la vez');
    await mouse.removePointer();
    await tester.pump();
  });

  testWidgets('una ruta encima cierra la caja de la de abajo', (tester) async {
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
        navigatorKey: nav,
        home: Scaffold(body: Center(child: _tip('A', 'tip A')))));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.text('A')));
    await tester.pump();
    expect(find.text('tip A'), findsOneWidget);
    nav.currentState!.push(PageRouteBuilder<void>(
        opaque: false,
        pageBuilder: (_, __, ___) => const SizedBox()));
    await tester.pumpAndSettle();
    expect(find.text('tip A'), findsNothing);
    expect(RetroHoverCard.anyShowing, isFalse);
    await mouse.removePointer();
    await tester.pump();
  });

  testWidgets('tooltip corto: el ▸ se despliega solo con la caja fijada',
      (tester) async {
    await tester.pumpWidget(_app(Align(
        alignment: Alignment.topLeft,
        child: _tip('A', '<b>Nombre</b><br>línea larga de detalle',
            foldAfter: 1))));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.text('A')));
    await tester.pump();
    final fold = find.byKey(const ValueKey('tip-fold-Más detalle'));
    final body = find.byKey(const ValueKey('tip-fold-body-Más detalle'));
    expect(fold, findsOneWidget);
    expect(body, findsNothing);
    // Sin fijar, Alt tampoco lo despliega.
    RetroHoverCard.altHeld.value = true;
    await tester.pump();
    expect(body, findsNothing);
    RetroHoverCard.altHeld.value = false;
    // Clic en el objetivo: fija; ahora el ▸ se abre.
    await mouse.down(tester.getCenter(find.text('A')));
    await mouse.up();
    await tester.pump();
    expect(RetroHoverCard.pinned, isTrue);
    await mouse.moveTo(tester.getCenter(fold));
    await tester.pump();
    expect(fold, findsOneWidget, reason: 'fijada no se cierra al salir');
    await mouse.down(tester.getCenter(fold));
    await mouse.up();
    await tester.pump();
    expect(body, findsOneWidget);
    // Un clic afuera la suelta y la cierra.
    await mouse.moveTo(const Offset(700, 500));
    await mouse.down(const Offset(700, 500));
    await mouse.up();
    await tester.pump();
    expect(fold, findsNothing);
    expect(RetroHoverCard.pinned, isFalse);
    await mouse.removePointer();
    await tester.pump();
  });

  testWidgets('sale del objetivo: se cierra en el acto y la siguiente abre ya',
      (tester) async {
    await tester.pumpWidget(_app(Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [_tip('A', 'tip A'), _tip('B', 'tip B')])));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.text('A')));
    await tester.pump();
    expect(find.text('tip A'), findsOneWidget);
    // Afuera: cerrada en el mismo cuadro, sin demora.
    await mouse.moveTo(const Offset(5, 5));
    await tester.pump();
    expect(find.text('tip A'), findsNothing);
    expect(RetroHoverCard.anyShowing, isFalse);
    // De A directo a B: B al instante.
    await mouse.moveTo(tester.getCenter(find.text('A')));
    await tester.pump();
    await mouse.moveTo(tester.getCenter(find.text('B')));
    await tester.pump();
    expect(find.text('tip A'), findsNothing);
    expect(find.text('tip B'), findsOneWidget);
    await mouse.removePointer();
    await tester.pump();
  });

  testWidgets('clic fija, segundo clic suelta; arrastrar no fija',
      (tester) async {
    await tester.pumpWidget(_app(Center(child: _tip('A', 'tip A'))));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    final a = tester.getCenter(find.text('A'));
    await mouse.moveTo(a);
    await tester.pump();
    await mouse.down(a);
    await mouse.up();
    await tester.pump();
    expect(RetroHoverCard.pinned, isTrue);
    // Fijada: salir del objetivo no la cierra.
    await mouse.moveTo(const Offset(5, 5));
    await tester.pump();
    expect(find.text('tip A'), findsOneWidget);
    await mouse.moveTo(a);
    await mouse.down(a);
    await mouse.up();
    await tester.pump();
    expect(RetroHoverCard.pinned, isFalse);
    expect(find.text('tip A'), findsNothing);
    // Un arrastre desde el objetivo la esconde y no la fija.
    await mouse.moveTo(const Offset(5, 5));
    await tester.pump();
    await mouse.moveTo(a);
    await tester.pump();
    expect(find.text('tip A'), findsOneWidget);
    await mouse.down(a);
    await mouse.moveTo(a + const Offset(40, 0));
    await mouse.up();
    await tester.pump();
    expect(RetroHoverCard.pinned, isFalse);
    expect(find.text('tip A'), findsNothing);
    await mouse.removePointer();
    await tester.pump();
  });

  testWidgets('ancho de la caja: de 280 a 440 px a 720p', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(Row(children: [
      _tip('A', 'x'),
      _tip('B', List.filled(60, 'palabra').join(' ')),
    ])));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    for (final t in ['A', 'B']) {
      await mouse.moveTo(tester.getCenter(find.text(t)));
      await tester.pump();
      final box = tester.getSize(find
          .ancestor(of: find.byType(RetroTipText), matching: find.byType(Container))
          .first);
      expect(box.width, inInclusiveRange(280, 440), reason: t);
    }
    await mouse.removePointer();
    await tester.pump();
  });

  test('a lo sumo 7 líneas a la vista: el resto se pliega', () {
    final msg = List.generate(10, (i) => 'línea $i').join('<br>');
    final (head, rest) = RetroTooltip.splitAt(msg, 7);
    expect(head.split('<br>'), hasLength(7));
    expect(rest.split('<br>'), hasLength(3));
  });
}
