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

// Vigil § 13.37: every evolution form in the middle of a horde, and the
// three form cards. OUT picks the folder (default the scratch review one).
// Run: flutter test tool/shots/vigil_forms_shots_test.dart
final out = Platform.environment['OUT'] ?? 'build/forms_review';
const sizes = <String, Size>{
  '1920x1080': Size(1920, 1080),
};

/// The weapon each form is shown on.
const shown = <EvoForm, WeaponKind>{
  EvoForm.split: WeaponKind.kunai,
  EvoForm.lance: WeaponKind.longbow,
  EvoForm.bounce: WeaponKind.rime,
  EvoForm.cluster: WeaponKind.emberpick,
  EvoForm.crater: WeaponKind.chili,
  EvoForm.quake: WeaponKind.greataxe,
  EvoForm.follow: WeaponKind.oil,
  EvoForm.whirl: WeaponKind.dawnsand,
  EvoForm.detonate: WeaponKind.lamp,
  EvoForm.push: WeaponKind.warhammer,
  EvoForm.implode: WeaponKind.echoflower,
  EvoForm.beat: WeaponKind.lantern,
  EvoForm.spin: WeaponKind.sabre,
  EvoForm.wave: WeaponKind.lance,
  EvoForm.combo: WeaponKind.mace,
};

Future<void> font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(rootBundle.load(f));
  }
  await l.load();
}

void main() {
  testWidgets('vigil evolution forms', (tester) async {
    Directory(out).createSync(recursive: true);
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

    final only = Platform.environment['FORMS']?.split(',');
    for (final e in sizes.entries) {
      tester.view.physicalSize = e.value;
      tester.view.devicePixelRatio = 1;
      for (final f in shown.entries) {
        if (only != null && !only.contains(f.key.name)) continue;
        final host = SurvivorHost(const LocalPlayer(name: 'Karmona', heroId: 'guerrero'), seed: 7)..start();
        final eng = host.engine!;
        var a = 0.0;
        for (var i = 0; i < 60 * 150; i++) {
          final p = eng.players.values.first;
          p.hp = p.maxHp;
          if (p.pendingPicks > 0) eng.pick(p.id, 0);
          a += 0.004;
          eng.setInput(p.id, math.cos(a), math.sin(a));
          eng.step(1 / 60);
        }
        final p = eng.players.values.first;
        // The middle of the map, in a horde that keeps coming.
        p.x = eng.layout.startX;
        p.y = eng.layout.startY;
        eng.foes.clear();
        var uid = 50000;
        void horde() {
          var near = 0;
          for (final f in eng.foes) {
            if ((f.x - p.x).abs() < 330 && (f.y - p.y).abs() < 200) near++;
          }
          for (var i = near; i < 34; i++) {
            final ang = (uid * 2.399) % (math.pi * 2);
            final d = 120 + (uid * 37 % 170);
            final kind = const [0, 1, 2, 4, 5][uid % 5];
            eng.foes.add(SFoe(uid++, kind, p.x + math.cos(ang) * d * 1.5,
                p.y + math.sin(ang) * d, 260));
          }
        }
        p.weapons
          ..clear()
          ..[f.value] = SurvivorCatalog.evoLevel;
        p.evoAxis[f.value] = f.key.name;
        p.affinity[f.value] = f.value.element == Element.none ? Element.fire : f.value.element;
        p.passives
          ..clear()
          ..[PassiveKind.might] = SurvivorCatalog.maxLevel;
        p.pendingPicks = 0;
        p.offer = const [];
        host.update(1 / 60);
        await tester.pumpWidget(app(host));
        // Walk slowly so the moving forms show, then snap mid-fight.
        final frames = f.key == EvoForm.detonate ? 200 : 110;
        var shot = 0, lastSwing = 0;
        for (var i = 0; i < frames + (f.key == EvoForm.combo ? 400 : 60); i++) {
          horde();
          // Three moments of the same fight, to pick the clearest; Combo
          // waits for its third swing.
          if (f.key == EvoForm.combo) {
            final n = p.swings[f.value] ?? 0;
            if (i >= 30 && shot < 3 && n > 0 && n % 3 == 0 && n != lastSwing) {
              lastSwing = n;
              await tester.pump(const Duration(milliseconds: 16));
              await tester.pump(const Duration(milliseconds: 16));
              await snap('form_${f.key.name}_${shot++}');
            }
          } else if (i >= frames && (i - frames) % 20 == 0) {
            await snap('form_${f.key.name}_${shot++}');
          }
          p.hp = p.maxHp;
          p.invuln = 1;
          if (p.pendingPicks > 0) {
            p.pendingPicks = 0;
            p.offer = const [];
          }
          eng.setInput(p.id, f.key == EvoForm.follow ? 0.6 : 0.12, 0.05);
          await tester.pump(const Duration(milliseconds: 16));
        }
        if (f.key == EvoForm.spin) {
          p.pendingPicks = 1;
          p.offer = [
            for (final c in f.value.evoChoices) 'e:${f.value.name}:$c',
            SurvivorEngine.evolveLater,
          ];
          p.weapons[f.value] = SurvivorCatalog.maxWeaponLevel;
          host.update(1 / 60);
          for (var i = 0; i < 4; i++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
          await snap('cards');
        }
        await tester.pumpWidget(const SizedBox());
        await host.leave();
      }
    }
    addTearDown(tester.view.reset);
  }, timeout: const Timeout(Duration(minutes: 20)));
}
