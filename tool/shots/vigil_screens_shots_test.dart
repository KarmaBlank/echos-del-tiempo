import 'dart:io';
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/core/i18n/locale_id.dart';
import 'package:echos_del_tiempo/core/i18n/string_tables.dart';
import 'package:echos_del_tiempo/core/i18n/strings.dart';
import 'package:echos_del_tiempo/features/combat/presentation/sprite_catalog.dart';
import 'package:echos_del_tiempo/games/survivor/data/survivor_save.dart';
import 'package:echos_del_tiempo/games/survivor/net/survivor_session.dart';
import 'package:echos_del_tiempo/games/survivor/presentation/survivor_screens.dart';
import 'package:echos_del_tiempo/games/survivor/presentation/survivor_sprites.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart' hide Element;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Vigil HUD and room at the six test sizes (survivor.md § 13.22).
// Run: flutter test tool/shots/vigil_screens_shots_test.dart
const out = 'docs/release_shots/vigil-v0.4.0';
const sizes = <String, Size>{
  '1280x720': Size(1280, 720),
  '1366x768': Size(1366, 768),
  '1280x1024': Size(1280, 1024),
  '1920x1080': Size(1920, 1080),
  '2560x1440': Size(2560, 1440),
  '3440x1440': Size(3440, 1440),
};

Future<void> font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(rootBundle.load(f));
  }
  await l.load();
}

void main() {
  testWidgets('vigil screens at six sizes', (tester) async {
    late SurvivorDeps deps;
    await tester.runAsync(() async {
      await font('PressStart2P', ['assets/fonts/PressStart2P-Regular.ttf']);
      await font('VT323', ['assets/fonts/VT323-Regular.ttf']);
      await font('AtkinsonHyperlegible', ['assets/fonts/AtkinsonHyperlegible-Regular.ttf']);
      final tables = await StringTables.load(rootBundle.loadString);
      final catalog = await SpriteCatalog.load();
      final sprites = await SurvivorSprites.load(catalog);
      deps = SurvivorDeps(
          strings: CatalogStrings(tables, LocaleId.source),
          sprites: sprites,
          store: SurvivorSaveStore(Directory('$out/save')),
          transport: null);
    });
    final key = GlobalKey();
    Future<void> snap(String name) async {
      await tester.runAsync(() async {
        final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 1);
        final data = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
    }

    for (final e in sizes.entries) {
      tester.view.physicalSize = e.value;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(RepaintBoundary(key: key, child: SurvivorApp(deps: deps)));
      await tester.pump(const Duration(milliseconds: 100));
      await snap('title_${e.key}');

      // The room, solo: shop on the right.
      final room = SurvivorHost(const LocalPlayer(name: 'Karmona', heroId: 'guerrero'), seed: 3);
      await tester.pumpWidget(RepaintBoundary(
          key: key,
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              builder: (c, child) {
                final s = MediaQuery.sizeOf(c);
                final k = survivorUiScale(s);
                return FittedBox(
                    fit: BoxFit.fill,
                    child: SizedBox(width: s.width / k, height: s.height / k, child: child));
              },
              home: SurvivorGameScreen(deps: deps, session: room))));
      await tester.pump(const Duration(milliseconds: 100));
      await snap('lobby_${e.key}');
      await tester.pumpWidget(const SizedBox());
      await room.leave();

      // A run at minute 6 with a full build.
      final host = SurvivorHost(const LocalPlayer(name: 'Karmona', heroId: 'guerrero'), seed: 3)..start();
      final eng = host.engine!;
      for (var i = 0; i < 60 * 370; i++) {
        final p = eng.players.values.first;
        p.hp = p.maxHp;
        if (p.pendingPicks > 0) eng.pick(p.id, 0);
        eng.step(1 / 60);
      }
      final p0 = eng.players.values.first;
      eng.chests.add((p0.x + 90, p0.y - 50));
      eng.cursed = (p0.x - 110, p0.y + 60);
      // Off-screen targets for the edge plates.
      eng.chests.add((p0.x + 900, p0.y + 200));
      eng.altar = (p0.x - 700, p0.y - 500, 0.3);
      host.update(1 / 60);
      await tester.pumpWidget(RepaintBoundary(
          key: key,
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              builder: (c, child) {
                final s = MediaQuery.sizeOf(c);
                final k = survivorUiScale(s);
                return FittedBox(
                    fit: BoxFit.fill,
                    child: SizedBox(width: s.width / k, height: s.height / k, child: child));
              },
              home: SurvivorGameScreen(deps: deps, session: host))));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await snap('run_${e.key}');
      eng.setInput(p0.id, 1, 0);
      host.useActive();
      for (var i = 0; i < 7; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await snap('dash_${e.key}');
      final p = eng.players.values.first;
      p.pendingPicks = 1;
      p.offer = const [];
      p.rerolls = 1;
      eng.reroll(p.id);
      host.update(1 / 60);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      await snap('pick_${e.key}');
      await tester.pumpWidget(const SizedBox());
      await host.leave();
    }
    addTearDown(tester.view.reset);
  }, timeout: const Timeout(Duration(minutes: 10)));
}
