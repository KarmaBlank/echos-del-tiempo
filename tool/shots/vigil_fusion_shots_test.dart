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

// Vigil § 13.39-13.40: the fusion cards, fused weapons fighting with the
// new elements, and the recipe book. OUT picks the folder.
// Run: flutter test tool/shots/vigil_fusion_shots_test.dart
final out = Platform.environment['OUT'] ?? 'build/fusion_review';
const sizes = <String, Size>{
  '1920x1080': Size(1920, 1080),
};

/// A scene: what the hero carries and which pair it fuses.
class Scene {
  const Scene(this.name, this.weapons, this.fuse);
  final String name;
  final Map<WeaponKind, int> weapons;
  final (WeaponKind, WeaponKind)? fuse;
}

const scenes = [
  // Fire + echo = poison; the shield's fire sets it off.
  Scene('poison', {WeaponKind.blade: 4, WeaponKind.spear: 4, WeaponKind.shield: 4},
      (WeaponKind.blade, WeaponKind.spear)),
  // Fire + frost = water; the axe's lightning electrocutes.
  Scene('water', {WeaponKind.blade: 4, WeaponKind.staff: 4, WeaponKind.axe: 4, WeaponKind.hammer: 3},
      (WeaponKind.blade, WeaponKind.staff)),
  // Lightning + echo = holy.
  Scene('holy', {WeaponKind.axe: 4, WeaponKind.spear: 4, WeaponKind.crossbow: 3},
      (WeaponKind.axe, WeaponKind.spear)),
];

Future<void> font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(rootBundle.load(f));
  }
  await l.load();
}

void main() {
  testWidgets('vigil fusion', (tester) async {
    Directory(out).createSync(recursive: true);
    final store = SurvivorSaveStore(Directory('$out/save'));
    final seed = SurvivorSave()
      ..recipes.addAll([
        SurvivorSave.recipeKey(WeaponKind.blade, WeaponKind.staff),
        SurvivorSave.recipeKey(WeaponKind.blade, WeaponKind.spear),
        SurvivorSave.recipeKey(WeaponKind.axe, WeaponKind.spear),
        SurvivorSave.recipeKey(WeaponKind.staff, WeaponKind.crossbow),
        SurvivorSave.recipeKey(WeaponKind.blade, WeaponKind.axe),
        SurvivorSave.recipeKey(WeaponKind.hammer, WeaponKind.shield),
        SurvivorSave.recipeKey(WeaponKind.staff, WeaponKind.anchor),
      ]);
    store.save(seed);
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
          store: store,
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

    Widget frame(Widget home) => RepaintBoundary(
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
            home: home));

    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;

    Future<(SurvivorHost, SHero)> warm() async {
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
      p.x = eng.layout.startX;
      p.y = eng.layout.startY;
      eng.foes.clear();
      p.passives
        ..clear()
        ..[PassiveKind.might] = 3;
      p.affinity.clear();
      p.leech.clear();
      p.evoAxis.clear();
      p.pendingPicks = 0;
      p.offer = const [];
      return (host, p);
    }

    final only = Platform.environment['SCENES']?.split(',');
    for (final sc in scenes) {
      if (only != null && !only.contains(sc.name)) continue;
      final (host, p) = await warm();
      final eng = host.engine!;
      p.weapons
        ..clear()
        ..addAll(sc.weapons);
      var uid = 50000;
      void horde() {
        var near = 0;
        for (final f in eng.foes) {
          if ((f.x - p.x).abs() < 330 && (f.y - p.y).abs() < 200) near++;
        }
        for (var i = near; i < 34; i++) {
          final ang = (uid * 2.399) % (math.pi * 2);
          final d = 110 + (uid * 37 % 170);
          final kind = const [0, 1, 2, 4, 5][uid % 5];
          eng.foes.add(SFoe(uid++, kind, p.x + math.cos(ang) * d * 1.5,
              p.y + math.sin(ang) * d, 420));
        }
      }
      host.update(1 / 60);
      await tester.pumpWidget(frame(SurvivorGameScreen(deps: deps, session: host)));
      for (var i = 0; i < 260; i++) {
        horde();
        if (i == 20 && sc.fuse != null) eng.fuse(p, sc.fuse!.$1, sc.fuse!.$2);
        if (i == 40) await snap('${sc.name}_banner');
        if (i >= 140 && (i - 140) % 40 == 0) await snap('${sc.name}_${(i - 140) ~/ 40}');
        p.hp = p.maxHp;
        p.invuln = 1;
        if (p.pendingPicks > 0) {
          p.pendingPicks = 0;
          p.offer = const [];
        }
        eng.setInput(p.id, 0.12, 0.05);
        await tester.pump(const Duration(milliseconds: 16));
      }
      if (sc.name == 'water') {
        // The fusion offer: one recipe known, the others still "?".
        p.weapons
          ..clear()
          ..addAll({WeaponKind.blade: 3, WeaponKind.shield: 3, WeaponKind.spear: 2, WeaponKind.rifle: 2});
        p.fused.clear();
        p.fusedEl.clear();
        p.fusionReady = true;
        p.pendingPicks = 1;
        p.offer = eng.debugRollOffer(p);
        host.update(1 / 60);
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        await snap('cards');
      }
      await tester.pumpWidget(const SizedBox());
      await host.leave();
    }

    if (only == null || only.contains('always')) {
      // § 13.41: the maxed-out cards, and the HUD once one is always on.
      final (host, p) = await warm();
      final eng = host.engine!;
      p.weapons.clear();
      for (final w in [WeaponKind.blade, WeaponKind.staff, WeaponKind.axe, WeaponKind.spear, WeaponKind.shield]) {
        p.weapons[w] = SurvivorCatalog.evoLevel;
        p.affinity[w] = w.element;
      }
      for (final k in PassiveKind.values.take(p.maxPassives)) {
        p.passives[k] = SurvivorCatalog.maxLevel;
      }
      p.pendingPicks = 1;
      p.offer = eng.debugRollOffer(p);
      host.update(1 / 60);
      await tester.pumpWidget(frame(SurvivorGameScreen(deps: deps, session: host)));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await snap('always_cards');
      await tester.tap(find.text(deps.t('hud.always')).at(1));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(p.always, 'surge');
      expect(p.surge, 1);
      await snap('always_hud');
      await tester.tap(find.text(deps
          .t('hud.always_on', {'name': deps.t('option.surge.name')})));
      await tester.pump(const Duration(milliseconds: 16));
      expect(p.always, isNull);
      await tester.pumpWidget(const SizedBox());
      await host.leave();
    }

    if (only == null || only.contains('book')) {
      await tester.pumpWidget(frame(SurvivorTitleScreen(deps: deps)));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(find.text(deps.t('book.title')));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await snap('book');
    }
    addTearDown(tester.view.reset);
  }, timeout: const Timeout(Duration(minutes: 20)));
}
