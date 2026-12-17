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

// Vigil § 13.27: the hero's tree, the Altar's subtabs, a swap, the
// Mirror and Guard shields and an evolution.
// Run: flutter test tool/shots/vigil_growth_shots_test.dart
const out = 'docs/release_shots/vigil-v0.7.0';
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
  testWidgets('vigil growth screens', (tester) async {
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
      // The room: the paladin's tree, then the Altar.
      final room = SurvivorHost(
          const LocalPlayer(name: 'Karmona', heroId: 'paladin'), seed: 3);
      await tester.pumpWidget(app(room));
      await settle();
      await tester.tap(find.textContaining(RegExp('RBOL')).first);
      await settle();
      await snap('tree_${e.key}');
      await tester.tap(find.textContaining(RegExp('ALTAR DE ECOS')).first);
      await settle();
      await tester.tap(find.textContaining(RegExp('SUPERVIVENCIA')).first);
      await settle();
      await snap('altar_${e.key}');
      await tester.pumpWidget(const SizedBox());
      await room.leave();

      // A run: shields up, slots full, a swap on offer.
      final host = SurvivorHost(
          const LocalPlayer(name: 'Karmona', heroId: 'paladin'), seed: 5)
        ..start();
      final eng = host.engine!;
      var a = 0.0;
      for (var i = 0; i < 60 * 90; i++) {
        final p = eng.players.values.first;
        p.hp = p.maxHp;
        if (p.pendingPicks > 0) eng.pick(p.id, 0);
        a += 0.004;
        eng.setInput(p.id, math.cos(a), math.sin(a));
        eng.step(1 / 60);
      }
      final p = eng.players.values.first;
      eng.setInput(p.id, 0, 0);
      p.passives
        ..clear()
        ..[PassiveKind.mirror] = 5
        ..[PassiveKind.guard] = 3
        ..[PassiveKind.might] = 2
        ..[PassiveKind.armor] = 2;
      p.pendingPicks = 1;
      p.offer = const ['p:mirror', 'p:guard', 'x:p:agility'];
      host.update(1 / 60);
      await tester.pumpWidget(app(host));
      await settle();
      await snap('swap_offer_${e.key}');
      eng.pick(p.id, 2);
      host.update(1 / 60);
      await settle();
      await snap('swap_out_${e.key}');
      eng.pick(p.id, p.offer.length - 1);
      p.pendingPicks = 0;
      p.offer = const [];
      // An evolution: the shield maxed with its partner, then evolved.
      p.weapons[WeaponKind.shield] = SurvivorCatalog.maxWeaponLevel;
      p.passives[WeaponKind.shield.partner] = SurvivorCatalog.maxLevel;
      p.pendingPicks = 1;
      p.offer = const ['e:shield:dmg'];
      eng.pick(p.id, 0);
      // The screen's own ticker steps the run and reads the marks.
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await snap('evolve_${e.key}');
      await tester.pumpWidget(const SizedBox());
      await host.leave();
    }
    addTearDown(tester.view.reset);
  }, timeout: const Timeout(Duration(minutes: 10)));
}
