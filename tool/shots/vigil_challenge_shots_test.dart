import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/core/i18n/locale_id.dart';
import 'package:echos_del_tiempo/core/i18n/string_tables.dart';
import 'package:echos_del_tiempo/core/i18n/strings.dart';
import 'package:echos_del_tiempo/features/combat/presentation/sprite_catalog.dart';
import 'package:echos_del_tiempo/games/survivor/data/survivor_save.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_catalog.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_engine.dart';
import 'package:echos_del_tiempo/games/survivor/net/survivor_session.dart';
import 'package:echos_del_tiempo/games/survivor/presentation/survivor_screens.dart';
import 'package:echos_del_tiempo/games/survivor/presentation/survivor_sprites.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart' hide Element;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Vigil's phase 2, challenge (survivor.md § 13.21): foe roles, elite
// auras, boss attacks with their warnings, altars and the boss chips.
// Run: flutter test tool/shots/vigil_challenge_shots_test.dart
const out = 'docs/release_shots/vigil-v0.6.0';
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
  testWidgets('vigil challenge screens', (tester) async {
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
      final host = SurvivorHost(const LocalPlayer(name: 'Karmona', heroId: 'paladin'), seed: 4)..start();
      final eng = host.engine!;
      for (var i = 0; i < 60 * 150; i++) {
        final p = eng.players.values.first;
        p.hp = p.maxHp;
        if (p.pendingPicks > 0) eng.pick(p.id, 0);
        eng.step(1 / 60);
      }
      final p = eng.players.values.first;
      Future<void> shoot(String name) async {
        // One snapshot every 1/15 s: step past one.
        for (var i = 0; i < 5; i++) {
          p.hp = p.maxHp;
          host.update(1 / 60);
        }
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        await snap('${name}_${e.key}');
      }

      await tester.pumpWidget(app(host));

      // Foe roles and elites near the hero.
      for (final (id, dx, dy, elite) in [
        ('esqueleto', 160.0, -60.0, false),
        ('caballeroCaido', -120.0, 40.0, false),
        ('lobo', 90.0, 110.0, true),
        ('necrofago', -200.0, -100.0, true),
      ]) {
        final f = SFoe(5000 + eng.foes.length, SurvivorCatalog.foeIndex(id), p.x + dx, p.y + dy, 400, elite: elite);
        if (elite) f.traits = id == 'lobo' ? 1 : 2;
        eng.foes.add(f);
      }
      eng.foes.last.aim = 0.4;
      eng.foes.firstWhere((f) => f.def.id == 'esqueleto').aim = 0.4;
      await shoot('roles');

      // A boss: a ram lane, puddles, a landing mark and its altars.
      final b = SFoe(6000, SurvivorCatalog.foeIndex('centinela'), p.x + 150, p.y - 40, 5000);
      b.brain = BossBrain(SurvivorCatalog.bossKit('centinela'))..phase = 2;
      eng.foes.add(b);
      eng.lanes.add(SLane(b.x, b.y, b.x - 380, b.y + 120, 70, 0.75)..warn = 0.3);
      eng.pools.add(SPool(p.x - 90, p.y + 80, 34, 8, 5));
      eng.pools.add(SPool(p.x + 60, p.y + 120, 34, 8, 5));
      eng.bossAltars.add(SBossAltar(b.uid, p.x - 160, p.y - 110)..progress = 0.4);
      eng.bossAltars.add(SBossAltar(b.uid, p.x + 900, p.y + 300));
      for (var k = 0; k < 14; k++) {
        if (k % 7 < 2) continue;
        final a = k * 3.14159 * 2 / 14;
        eng.foeShots.add(SShot(ShotKind.spit, '', b.x + 60 * math.cos(a), b.y + 60 * math.sin(a), 0, 0,
            damage: 1, life: 5, radius: 7, el: Element.echo));
      }
      await shoot('boss');
      eng.bossAltars.clear();
      b.brain!.ward = Element.frost;
      b.brain!.wardLeft = 5;
      await shoot('ward');
      await tester.pumpWidget(const SizedBox());
      await host.leave();
    }
    addTearDown(tester.view.reset);
  }, timeout: const Timeout(Duration(minutes: 10)));
}
