import 'dart:io';
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/features/world/presentation/panels/town_build_palette.dart';
import 'package:echos_del_tiempo/features/world/presentation/world_strings.dart';
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/cozy_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/light_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/mine_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/models/life_skills.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/rules/cozy_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/mining_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/sky_rules.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../game_engine/session_test_helpers.dart';
import '../../real_fonts.dart';
import 'fishing_map_harness.dart';

/// Town lights (cozy_life.md § 2.0). `LIGHTS_PREVIEW=<folder>` saves the
/// images.
void main() {
  final found = [
    for (final d in kFarmDecos.values)
      if (d.found) d.id
  ];

  test('cada luz existe; las nuevas empiezan sin descubrir y se guardan', () {
    expect(kFarmDecos['lamp']!.light, isNotNull);
    expect(kFarmDecos['lamp']!.found, isFalse);
    expect(found, hasLength(4));
    var p = newProfile('Ana', 'guerrero').copyWith(credits: 1000);
    for (final d in kFarmDecos.values.where((d) => d.light != null)) {
      expect(kLightDefs, contains(d.light), reason: d.id);
    }
    for (final id in found) {
      expect(CozyRules.decorLocked(p, id), isNotNull, reason: id);
      p = CozyRules.findLight(p, id)!;
      expect(CozyRules.findLight(p, id), isNull, reason: 'only once');
      expect(CozyRules.decorLocked(p, id), isNull, reason: id);
    }
    final back = LifeSkills.fromJson(p.life.toJson());
    expect(back.glows, found.toSet());
    expect(back, p.life);
    expect(LifeSkills.fromJson(const {}).glows, isEmpty);
    expect(
        LifeSkills.fromJson(const {
          'gl': ['lamp', 'nope', 3]
        }).glows,
        isEmpty);
  });

  test('juntar los hongos de la mina los desbloquea para todos ahí', () {
    final e = sessionEngine(zones: true);
    GameSession s = e.addPlayer(
        e.create(), 'p0', newProfile('Ana', 'guerrero').copyWith(level: 40))!
        .state;
    s = e.addPlayer(s, 'p1', newProfile('Beto', 'mago'))!.state;
    (String, int, int)? spot;
    for (final biome in kBiomeBases.keys) {
      for (var l = 0; l < MiningRules.levels && spot == null; l++) {
        final place = MiningRules.placeOf(biome, 0, l);
        final lvl = MiningRules.level(place, worldId: s.worldId)!;
        for (var y = 1; y < lvl.height - 1 && spot == null; y++) {
          for (var x = 1; x < lvl.width - 1 && spot == null; x++) {
            if (lvl.at(x, y) == MineTile.mushroom) spot = (place, x, y);
          }
        }
      }
    }
    final (place, x, y) = spot!;
    s = s.copy()..place = place;
    for (final p in s.playerList) {
      p
        ..x = (x + 0.5) * 16
        ..y = (y + 0.5) * 16;
    }
    s = e.apply(s, 'p0', MineAction(MineOp.use, x: x, y: y))!.state;
    for (final p in s.playerList) {
      expect(p.profile.life.glows, {'glow_mushroom'}, reason: p.name);
    }
  });

  test('ver de cerca una planta luminosa la desbloquea solo a quien la ve',
      () {
    final e = sessionEngine(zones: true);
    for (final biome in kBiomeBases.keys) {
      final lay = biomeLayout(biome)!;
      for (var y = 0; y < BiomeLayout.height; y++) {
        for (var x = 0; x < BiomeLayout.width; x++) {
          if (lay.baseTile(x, y) != Tile.glowPlant) continue;
          var s = e.addPlayer(e.create(), 'p0', newProfile('Ana', 'guerrero'))!
              .state;
          s = e.addPlayer(s, 'p1', newProfile('Beto', 'mago'))!.state;
          s = s.copy()..place = biome;
          s.players['p0']!
            ..x = (x + 0.5) * 16
            ..y = (y + 0.5) * 16;
          s.players['p1']!
            ..x = 24
            ..y = 24;
          expect(CozyRules.seesGlowPlant(lay, 24, 24), isFalse);
          for (var i = 0; i < 12; i++) {
            s = e.tick(s, 0.1).state;
          }
          expect(s.players['p0']!.profile.life.glows, {'glow_plant'});
          expect(s.players['p1']!.profile.life.glows, isEmpty);
          return;
        }
      }
    }
    fail('no glowing plant in any biome');
  });

  testWidgets('pestaña LUZ: ??? hasta descubrirlas, y alumbran de noche',
      (tester) async {
    tester.view.physicalSize = const ui.Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await loadRealFonts(tester);
    final h = await FishingMapHarness.pump(tester,
        profile: PlayerProfile(
            name: 'Ana',
            classId: 'guerrero',
            credits: 60000,
            life: LifeSkills(glows: const {'glow_mushroom'})));
    final out = Platform.environment['LIGHTS_PREVIEW'];
    Future<void> shot(String name) async {
      if (out == null) return;
      await tester.runAsync(() async {
        final layer =
            tester.binding.renderViews.first.debugLayer! as OffsetLayer;
        final img = await layer.toImage(const ui.Rect.fromLTWH(0, 0, 1280, 720));
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    expect(h.c.enterTownEdit(), isTrue);
    h.c.setBuildOpen(true);
    await h.frames(3);
    final s = worldStrings(tester.element(find.byType(TownBuildPalette)));
    final light = {
      for (final p in TownBuildPalette.pieces(s, h.c))
        if (p.category == TownPieceCategory.light) p.id: p
    };
    expect(light.keys, containsAll(['faro', 'lamp', ...found]));
    expect(light['glow_mushroom']!.enabled, isTrue);
    for (final id in found.where((id) => id != 'glow_mushroom')) {
      expect((light[id]!.unknown, light[id]!.name, light[id]!.enabled),
          (true, '???', false));
    }
    await tester.ensureVisible(
        find.byKey(const ValueKey('town-build-filter-light')));
    await h.frames(2);
    await tester.tap(find.byKey(const ValueKey('town-build-filter-light')));
    await h.frames(2);
    await tester.tap(find.byKey(const ValueKey('town-edit-build-echo_crystal')));
    await h.frames(2);
    expect(find.text('???'), findsWidgets);
    expect(tester.takeException(), isNull);
    await shot('palette');
    h.c.exitTownEdit();

    // Night: every one of them in a row next to the player.
    final (ox, oy) = h.c.session!.town.origin;
    final tx = (h.c.local.x / 16).floor() - ox;
    final ty = (h.c.local.y / 16).floor() - oy;
    h.c.debugTown((t) => t.copyWith(
        sky: t.sky.copyWith(day: 1, clock: SkyRules.daySec + SkyRules.nightSec / 2),
        decor: [
          for (final (i, id) in ['lamp', ...found].indexed)
            (id, tx + 1 + i * 2, ty - 3),
        ]));
    await h.frames(10);
    expect(tester.takeException(), isNull);
    await shot('night');
  });
}
