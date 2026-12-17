import 'dart:convert';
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

// Vigil § 13.29-13.30: the new weapons in a run and the achievements
// with their subtabs.
// Run: flutter test tool/shots/vigil_arsenal_shots_test.dart
const out = 'docs/release_shots/vigil-v0.9.0';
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
  testWidgets('vigil arsenal screens', (tester) async {
    late SurvivorDeps deps;
    await tester.runAsync(() async {
      await font('PressStart2P', ['assets/fonts/PressStart2P-Regular.ttf']);
      await font('VT323', ['assets/fonts/VT323-Regular.ttf']);
      await font('AtkinsonHyperlegible', ['assets/fonts/AtkinsonHyperlegible-Regular.ttf']);
      final save = SurvivorSave(essence: 2600, heroes: {'paladin'})
        ..heroId = 'paladin'
        ..perks['armor'] = 2
        ..perks['might'] = 3;
      for (final n in [TreeNode.edge, TreeNode.altA, TreeNode.traitI]) {
        (save.tree['paladin'] ??= {}).add(n.name);
      }
      save.actives['paladin'] = ActiveKind.dash.name;
      Directory('$out/save').createSync(recursive: true);
      File('$out/save/vigil_save.json').writeAsStringSync(jsonEncode(save.toJson()));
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

    Future<void> settle([int n = 6]) async {
      for (var i = 0; i < n; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    for (final e in sizes.entries) {
      tester.view.physicalSize = e.value;
      tester.view.devicePixelRatio = 1;
      // The achievements, weapons subtab.
      await tester.pumpWidget(RepaintBoundary(key: key, child: SurvivorApp(deps: deps)));
      await settle();
      await tester.tap(find.text('LOGROS').first);
      await settle(10);
      await snap('achievements_${e.key}');
      await tester.pumpWidget(const SizedBox());

      // A run with a handful of the new weapons at work.
      final host = SurvivorHost(
          const LocalPlayer(name: 'Karmona', heroId: 'guerrero'), seed: 5)
        ..start();
      final eng = host.engine!;
      var a = 0.0;
      for (var i = 0; i < 60 * 60; i++) {
        final p = eng.players.values.first;
        p.hp = p.maxHp;
        if (p.pendingPicks > 0) eng.pick(p.id, 0);
        a += 0.004;
        eng.setInput(p.id, math.cos(a), math.sin(a));
        eng.step(1 / 60);
      }
      final p = eng.players.values.first;
      p.pendingPicks = 0;
      p.offer = const [];
      p.weapons
        ..clear()
        ..[WeaponKind.grimoire] = 5
        ..[WeaponKind.chili] = 5
        ..[WeaponKind.relic] = 5
        ..[WeaponKind.lance] = 5
        ..[WeaponKind.minions] = SurvivorCatalog.evoLevel;
      eng.setInput(p.id, 0, 0);
      await tester.pumpWidget(app(host));
      for (var i = 0; i < 70; i++) {
        p.hp = p.maxHp;
        await tester.pump(const Duration(milliseconds: 16));
      }
      await snap('weapons_${e.key}');
      // An affinity offer: what the evolution adds, and what that does.
      p.weapons[WeaponKind.grimoire] = SurvivorCatalog.affinityLevel;
      p.offer = [
        for (final el in const ['fire', 'frost', 'shock', 'echo'])
          'a:grimoire:$el',
      ];
      p.pendingPicks = 1;
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await snap('fusion_${e.key}');
      await tester.pumpWidget(const SizedBox());
      await host.leave();
    }
    addTearDown(tester.view.reset);
  }, timeout: const Timeout(Duration(minutes: 10)));
}
