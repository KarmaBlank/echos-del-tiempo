import 'dart:math' as math;
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/core/i18n/locale_id.dart';
import 'package:echos_del_tiempo/core/i18n/string_tables.dart';
import 'package:echos_del_tiempo/core/i18n/strings.dart';
import 'package:echos_del_tiempo/features/combat/presentation/sprite_catalog.dart';
import 'package:echos_del_tiempo/games/survivor/data/survivor_save.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_achievements.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_catalog.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_engine.dart';
import 'package:echos_del_tiempo/games/survivor/net/survivor_session.dart';
import 'package:echos_del_tiempo/games/survivor/presentation/survivor_screens.dart';
import 'package:echos_del_tiempo/games/survivor/presentation/survivor_sprites.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart' hide Element;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Vigil § 13.28: the five-row tree with its choices and the Altar's
// ten perks per subtab.
// Run: flutter test tool/shots/vigil_depth_shots_test.dart
const out = 'docs/release_shots/vigil-v0.11.0';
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
  testWidgets('vigil hero identity screens', (tester) async {
    late SurvivorDeps deps;
    await tester.runAsync(() async {
      await font('PressStart2P', ['assets/fonts/PressStart2P-Regular.ttf']);
      await font('VT323', ['assets/fonts/VT323-Regular.ttf']);
      await font('AtkinsonHyperlegible', ['assets/fonts/AtkinsonHyperlegible-Regular.ttf']);
      final save = SurvivorSave(
          essence: 6000,
          heroes: {'paladin', 'tirador', 'maga'},
          mastery: {'tirador': SurvivorCatalog.masteryTotal(4) + 300})
        ..heroId = 'tirador'
        ..stats[Stat.combos] = 400
        ..stats[Stat.kills] = 3000;
      save.startWeapon['tirador'] = 'rifle';
      for (final n in [TreeNode.edge, TreeNode.sharpen, TreeNode.drill]) {
        save.buyNode('tirador', n);
      }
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
      final room = SurvivorHost(
          const LocalPlayer(name: 'Karmona', heroId: 'tirador'), seed: 3);
      await tester.pumpWidget(app(room));
      await settle();
      await snap('marksman_${e.key}');
      await tester.tap(find.textContaining(RegExp('RBOL')).first);
      await settle();
      await tester.tap(find.byType(InkWell).at(20));
      await settle();
      await snap('mastery_tree_${e.key}');
      await tester.pumpWidget(const SizedBox());
      await room.leave();

      for (final (hero, setup) in [
        ('guerrero', (SHero p) => p.streak = 14),
        ('maga', (SHero p) => p.channel = 0.7),
      ]) {
        final host = SurvivorHost(
            LocalPlayer(name: 'Karmona', heroId: hero), seed: 4)
          ..start();
        final eng = host.engine!;
        for (var i = 0; i < 60 * 15; i++) {
          final p = eng.players.values.first;
          p.hp = p.maxHp;
          if (p.pendingPicks > 0) eng.pick(p.id, 0);
          eng.setInput(p.id, math.cos(i / 90), math.sin(i / 90));
          eng.step(1 / 60);
        }
        final p = eng.players.values.first;
        p.pendingPicks = 0;
        p.offer = const [];
        eng.setInput(p.id, 0, 0);
        setup(p);
        await tester.pumpWidget(app(host));
        for (var i = 0; i < 20; i++) {
          setup(p);
          await tester.pump(const Duration(milliseconds: 16));
        }
        await snap('rule_${hero}_${e.key}');
        await tester.pumpWidget(const SizedBox());
        await host.leave();
      }
    }
    addTearDown(tester.view.reset);
  }, timeout: const Timeout(Duration(minutes: 10)));
}
