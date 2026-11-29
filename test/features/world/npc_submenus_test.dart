import 'dart:io';
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:echos_del_tiempo/features/world/presentation/panels/biome_npc_panel.dart';
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../game_engine/session_test_helpers.dart';
import '../panel_test_harness.dart';

// Submenus of a resident (ui_minimal.md § 10.2). PNGs only with
// PREVIEW_SHOTS=1.
final _on = Platform.environment['PREVIEW_SHOTS'] != null;
final _shot = GlobalKey();

Future<void> _save(WidgetTester t, String name) async {
  if (!_on) return;
  await t.runAsync(() async {
    final b =
        _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final png = await (await b.toImage()).toByteData(
        format: ui.ImageByteFormat.png);
    File('docs/preview/npc_menus/$name.png')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Finder _k(String k) => find.byKey(ValueKey(k));

void main() {
  for (final (npc, trade) in const [('brann', true), ('ilda', false)]) {
    testWidgets('submenús de $npc', (t) async {
      final c = await pumpPanel(t,
          profile: newProfile('Ana', 'guerrero'),
          build: (v, c) => RepaintBoundary(
              key: _shot, child: BiomeNpcPanel(view: v, controller: c)));
      t.view.physicalSize = const Size(1280, 720);
      c.session!.town = c.session!.town
          .withResident(ResidentState(npc, invited: true, house: 1));
      c.openResident(kBiomeNpcs.firstWhere((n) => n.id == npc));
      await t.pump();
      await t.pump();
      await t.tap(_k('ds-dialogue-text'), warnIfMissed: false);
      await t.pump();

      // A group with one option is that option.
      expect(_k('npc-group-trade'), trade ? findsOneWidget : findsNothing);
      expect(_k('npc-choice-comprar'), trade ? findsNothing : findsOneWidget);
      expect(_k('npc-choice-regalar'), findsNothing);
      expect(_k('npc-close').hitTestable(), findsOneWidget);
      await _save(t, 'root_$npc');

      await t.tap(_k('npc-group-bond'));
      await t.pump();
      expect(_k('npc-choice-casa').hitTestable(), findsOneWidget);
      expect(_k('npc-group-back').hitTestable(), findsOneWidget);
      expect(_k('npc-close'), findsNothing);
      await _save(t, 'bond_$npc');

      // Esc goes back one level instead of closing.
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pump();
      expect(_k('npc-group-bond'), findsOneWidget);

      // From a window, back to its submenu.
      await t.tap(_k('npc-group-bond'));
      await t.pump();
      await t.tap(_k('npc-choice-casa'));
      await t.pump();
      await t.tap(_k('npc-back'));
      await t.pump();
      expect(_k('npc-group-back'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('menú largo: lo fijo se ve y las flechas hacen scroll',
      (t) async {
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
                height: 200,
                child: DsChoiceMenu([
                  for (var i = 0; i < 20; i++)
                    DsChoice('Opción $i', key: ValueKey('o$i'), onSelected: () {}),
                  DsChoice('Adiós',
                      key: const ValueKey('bye'),
                      pinned: true,
                      onSelected: () {}),
                ], scroll: true)))));
    await t.pump();
    expect(_k('bye').hitTestable(), findsOneWidget);
    expect(_k('o15').hitTestable(), findsNothing);
    for (var i = 0; i < 15; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pump();
    }
    expect(_k('o15').hitTestable(), findsOneWidget);
    expect(_k('bye').hitTestable(), findsOneWidget);
  });
}
