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
import 'package:echos_del_tiempo/app/design/ds_components.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart' hide Element;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Vigil § 13.24: evolution hints with icons, the evolved weapon's
// tooltip and the three cards once everything is maxed.
// Run: flutter test tool/shots/vigil_evo_shots_test.dart
const out = 'docs/release_shots/vigil-v0.6.1';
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
  testWidgets('vigil evolution screens', (tester) async {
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

    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    for (final e in sizes.entries) {
      tester.view.physicalSize = e.value;
      tester.view.devicePixelRatio = 1;
      final host = SurvivorHost(const LocalPlayer(name: 'Karmona', heroId: 'paladin'), seed: 5)..start();
      final eng = host.engine!;
      var a = 0.0;
      for (var i = 0; i < 60 * 120; i++) {
        final p = eng.players.values.first;
        p.hp = p.maxHp;
        if (p.pendingPicks > 0) eng.pick(p.id, 0);
        a += 0.004;
        eng.setInput(p.id, math.cos(a), math.sin(a));
        eng.step(1 / 60);
      }
      final p = eng.players.values.first;
      eng.setInput(p.id, 0, 0);
      // A hand that still has room: weapon and passive cards with the
      // evolution hint and its icon.
      p.weapons
        ..clear()
        ..[WeaponKind.shield] = 6
        ..[WeaponKind.blade] = SurvivorCatalog.evoLevel;
      p.evoAxis[WeaponKind.blade] = 'dmg';
      p.passives
        ..clear()
        ..[PassiveKind.might] = SurvivorCatalog.maxLevel
        ..[PassiveKind.vitality] = 2;
      p.pendingPicks = 1;
      p.offer = const ['w:shield', 'p:vitality', 'w:axe'];
      host.update(1 / 60);
      await tester.pumpWidget(app(host));
      await settle();
      await snap('hints_${e.key}');
      // Everything maxed: keep a potion, overflow or heal.
      p.weapons.clear();
      for (final w in [WeaponKind.blade, WeaponKind.shield, WeaponKind.axe,
          WeaponKind.staff, WeaponKind.tome]) {
        p.weapons[w] = SurvivorCatalog.evoLevel;
        p.evoAxis[w] = 'area';
      }
      p.passives.clear();
      for (final k in [PassiveKind.might, PassiveKind.vitality,
          PassiveKind.reach, PassiveKind.spirit]) {
        p.passives[k] = SurvivorCatalog.maxLevel;
      }
      p.potions = 2;
      p.surge = 3;
      p.pendingPicks = 1;
      p.offer = const [];
      p.rerolls = 1;
      eng.reroll(p.id);
      host.update(1 / 60);
      await settle();
      await snap('maxed_${e.key}');
      // The evolved weapon's tooltip says what it carries.
      p.pendingPicks = 0;
      p.offer = const [];
      host.update(1 / 60);
      await settle();
      final tip = find.byWidgetPredicate((w) =>
          w is DsTooltip &&
          w.card is DsTooltipCard &&
          (w.card as DsTooltipCard).title == deps.strings.t('ui.survivor.weapon.blade.evo'));
      final g = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await g.addPointer(location: Offset.zero);
      await g.moveTo(tester.getCenter(tip.first));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      await snap('evolved_tip_${e.key}');
      await g.removePointer();
      await tester.pumpWidget(const SizedBox());
      await host.leave();
    }
    addTearDown(tester.view.reset);
  }, timeout: const Timeout(Duration(minutes: 10)));
}
