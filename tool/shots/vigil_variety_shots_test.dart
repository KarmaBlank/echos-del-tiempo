import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/core/i18n/locale_id.dart';
import 'package:echos_del_tiempo/core/i18n/string_tables.dart';
import 'package:echos_del_tiempo/core/i18n/strings.dart';
import 'package:echos_del_tiempo/features/combat/presentation/sprite_catalog.dart';
import 'package:echos_del_tiempo/games/survivor/data/survivor_save.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_catalog.dart';
import 'package:echos_del_tiempo/games/survivor/net/survivor_session.dart';
import 'package:echos_del_tiempo/games/survivor/presentation/survivor_screens.dart';
import 'package:echos_del_tiempo/games/survivor/presentation/survivor_sprites.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart' hide Element;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Vigil's phase 3, variety (survivor.md § 13.23): the two new heroes,
// affinity and evolution-axis picks, and the banish button.
// Run: flutter test tool/shots/vigil_variety_shots_test.dart
const out = 'docs/release_shots/vigil-v0.5.0';
const sizes = <String, Size>{
  '1280x720': Size(1280, 720),
  '1920x1080': Size(1920, 1080),
};

Future<void> font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(rootBundle.load(f));
  }
  await l.load();
}

void main() {
  testWidgets('vigil variety screens', (tester) async {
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

    Widget app(SurvivorSession s) => RepaintBoundary(
        key: key,
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            builder: (c, child) {
              final sz = MediaQuery.sizeOf(c);
              final k = survivorUiScale(sz);
              return FittedBox(
                  fit: BoxFit.fill,
                  child: SizedBox(width: sz.width / k, height: sz.height / k, child: child));
            },
            home: SurvivorGameScreen(deps: deps, session: s)));

    for (final e in sizes.entries) {
      tester.view.physicalSize = e.value;
      tester.view.devicePixelRatio = 1;
      for (final hero in ['maga_nigromante', 'tirador_francotirador']) {
        final host = SurvivorHost(LocalPlayer(name: 'Karmona', heroId: hero), seed: 5)..start();
        final eng = host.engine!;
        var a = 0.0;
        for (var i = 0; i < 60 * 200; i++) {
          final p = eng.players.values.first;
          p.hp = p.maxHp;
          if (p.pendingPicks > 0) eng.pick(p.id, 0);
          a += 0.004;
          eng.setInput(p.id, math.cos(a), math.sin(a));
          eng.step(1 / 60);
        }
        final p = eng.players.values.first;
        eng.setInput(p.id, 0, 0);
        eng.useActive(p.id);
        host.update(1 / 60);
        await tester.pumpWidget(app(host));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        await snap('${hero}_${e.key}');
        if (hero == 'maga_nigromante') {
          // Affinity: the weapon picks its element.
          p.weapons[WeaponKind.minions] = SurvivorCatalog.affinityLevel;
          p.affinity.remove(WeaponKind.minions);
          p.pendingPicks = 1;
          p.offer = const [];
          p.rerolls = 1;
          eng.reroll(p.id);
          host.update(1 / 60);
          await tester.pump(const Duration(milliseconds: 16));
          await tester.pump(const Duration(milliseconds: 16));
          await snap('affinity_${e.key}');
        } else {
          // Evolution: pick an axis; the fusion is named.
          p.weapons[WeaponKind.turret] = SurvivorCatalog.maxWeaponLevel;
          p.affinity[WeaponKind.turret] = Element.frost;
          p.passives[WeaponKind.turret.partner] = SurvivorCatalog.maxLevel;
          p.pendingPicks = 1;
          p.offer = const [];
          p.rerolls = 1;
          eng.reroll(p.id);
          host.update(1 / 60);
          await tester.pump(const Duration(milliseconds: 16));
          await tester.pump(const Duration(milliseconds: 16));
          await snap('evolution_${e.key}');
          // A normal draw, with the banish buttons.
          p.weapons[WeaponKind.turret] = SurvivorCatalog.evoLevel;
          p.pendingPicks = 1;
          p.offer = const [];
          p.rerolls = 1;
          eng.reroll(p.id);
          host.update(1 / 60);
          await tester.pump(const Duration(milliseconds: 16));
          await tester.pump(const Duration(milliseconds: 16));
          await snap('banish_${e.key}');
        }
        await tester.pumpWidget(const SizedBox());
        await host.leave();
      }
    }
    addTearDown(tester.view.reset);
  }, timeout: const Timeout(Duration(minutes: 10)));
}
