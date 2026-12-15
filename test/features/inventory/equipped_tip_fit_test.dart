import 'package:echos_del_tiempo/app/theme/retro_hover_card.dart';
import 'package:echos_del_tiempo/app/theme/ui_theme.dart';
import 'package:echos_del_tiempo/core/settings/game_settings.dart';
import 'package:echos_del_tiempo/features/world/presentation/panels/character_panel.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../panel_test_harness.dart';
import 'loot_fixtures.dart';

// La ficha de la EQUIPADA del INVENTARIO (v0.13.4): el texto usa todo el
// ancho interior de la caja, la caja entra entera en la pantalla sin
// tapar su casilla, y la explicación de una palabra subrayada se ve al
// pasar el mouse sin fijar la caja (item_tip_blocks.md § 1.5).

Future<TestGesture> _open(WidgetTester tester, Size screen) async {
  await pumpPanel(tester,
      profile: lootWarrior(level: 14).copyWith(equipped: 'e1'),
      textSize: TextSize.normal,
      build: (v, c) => CharacterPanel(
          view: v, controller: c, initialTab: CharacterTab.inventory));
  tester.view.physicalSize = screen;
  await tester.pump();
  await tester.pump();
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  await mouse.moveTo(
      tester.getCenter(find.byKey(const ValueKey('inv-equipped'))));
  await tester.pump();
  return mouse;
}

Finder get _card => find
    .ancestor(
        of: find.byKey(const ValueKey('retro-tip-scroll')),
        matching: find.byType(Container))
    .first;

void main() {
  for (final screen in [const Size(1920, 1080), const Size(1280, 720)]) {
    testWidgets('texto a todo el ancho y caja en pantalla ($screen)',
        (tester) async {
      final mouse = await _open(tester, screen);
      final card = tester.getRect(_card);
      final inner = card.width -
          RetroHoverCard.padding.horizontal -
          2 * UiTheme.buttonBorderWidth;
      final folds = tester.getRect(find.byKey(const ValueKey('inv-tip-folds')));
      expect(folds.width, greaterThanOrEqualTo(inner * 0.9));
      // Las reglas `<hr>` también.
      for (final e in find
          .byWidgetPredicate((w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('tip-rule-'))
          .evaluate()) {
        expect((e.renderObject! as RenderBox).size.width,
            greaterThanOrEqualTo(inner * 0.9));
      }
      // Entera en la pantalla y sin tapar la casilla.
      expect((Offset.zero & screen).inflate(0.5).contains(card.topLeft),
          isTrue);
      expect((Offset.zero & screen).inflate(0.5).contains(card.bottomRight),
          isTrue);
      expect(
          card.overlaps(
              tester.getRect(find.byKey(const ValueKey('inv-equipped')))),
          isFalse);
      // La ayuda del pie se ve.
      final hint = tester.getRect(find.byKey(const ValueKey('retro-tip-hint')));
      expect(card.contains(hint.center), isTrue);
      await mouse.removePointer();
    });
  }

  testWidgets('palabra subrayada sin fijar: la explicación se ve',
      (tester) async {
    final mouse = await _open(tester, const Size(1280, 720));
    expect(RetroHoverCard.pinned, isFalse);
    // Un término de la ficha (`<term>`): su posición en el párrafo.
    final folds = find.byKey(const ValueKey('inv-tip-folds'));
    Offset? at;
    for (final e in find
        .descendant(of: folds, matching: find.byType(RichText))
        .evaluate()) {
      final r = e.renderObject! as RenderParagraph;
      final start = _termStart(r.text);
      if (start == null) continue;
      final box = r.getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: start + 1)).first;
      at = r.localToGlobal(box.toRect().center);
      break;
    }
    expect(at, isNotNull);
    // From the cell to the card across the gap between them, then onto
    // the word (a straight jump onto another cell would switch to it).
    final cellRect =
        tester.getRect(find.byKey(const ValueKey('inv-equipped')));
    final card0 = tester.getRect(_card);
    await mouse.moveTo(Offset(
        (card0.right + cellRect.left) / 2, cellRect.center.dy));
    await tester.pump();
    await mouse.moveTo(at!);
    await tester.pump();
    // The mouse keeps moving over the word.
    await mouse.moveTo(at + const Offset(1, 0));
    await tester.pump();
    expect(RetroHoverCard.pinned, isFalse);
    expect(RetroHoverCard.anyShowing, isTrue);
    final detail = find.byKey(const ValueKey('tip-term-detail'));
    expect(detail, findsOneWidget);
    final card = tester.getRect(_card);
    final d = tester.getRect(detail);
    expect(card.contains(d.topLeft) && card.contains(d.bottomRight - const Offset(0.5, 0.5)), isTrue);
    // Fuera de la caja: se cierra (no queda pegada).
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(RetroHoverCard.anyShowing, isFalse);
    await mouse.removePointer();
  });
}

/// Offset of the first `<term>` span (the one with `onEnter`) in [root].
int? _termStart(InlineSpan root) {
  var offset = 0;
  int? walk(InlineSpan s) {
    if (s is TextSpan && s.onEnter != null) return offset;
    if (s is TextSpan) offset += s.text?.length ?? 0;
    if (s is PlaceholderSpan) offset += 1;
    int? found;
    s.visitDirectChildren((c) {
      found = walk(c);
      return found == null;
    });
    return found;
  }

  return walk(root);
}
