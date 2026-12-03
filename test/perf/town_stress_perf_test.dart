import 'dart:convert';

import 'package:echos_del_tiempo/app/app.dart';
import 'package:echos_del_tiempo/core/perf/frame_stats.dart';
import 'package:echos_del_tiempo/core/settings/game_settings.dart';
import 'package:echos_del_tiempo/core/settings/settings_providers.dart';
import 'package:echos_del_tiempo/features/combat/presentation/game_sprites.dart';
import 'package:echos_del_tiempo/features/combat/presentation/sprite_catalog.dart';
import 'package:echos_del_tiempo/features/world/presentation/map/map_game.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_controller.dart';
import 'package:echos_del_tiempo/features/world/presentation/world_screen.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/profile_store.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/session_engine.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../game_engine/session_test_helpers.dart';
import '../real_fonts.dart';


/// The biggest town (6 expansions) packed with planted farms, each with
/// helpers, plus full coops and barns and a storm at night: the case of
/// a player whose frames dropped with "a lot of farms".
Map<String, Object?> _stressTown({
  bool crops = true,
  bool helpers = true,
  bool animals = true,
  bool night = true,
  int fishers = 0,
}) {
  final builds = <Map<String, Object?>>[];
  var n = 0;
  const seeds = ['trigo_dorado', 'helecho_dulce', 'calabaza_sendero'];
  for (var gy = -6; gy <= 22; gy += 6) {
    for (var gx = -6; gx <= 46; gx += 8) {
      builds.add({
        'id': 'h${n++}',
        'k': 'huerta',
        'p': [
          [gx, gy, 6, 4]
        ],
        'pl': {
          for (var x = 0; x < 6; x++)
            for (var y = 0; y < 4; y++)
              '$x,$y': crops
                  ? {
                      's': seeds[(x + y + n) % 3],
                      'g': 40.0 + 30 * ((x * 7 + y * 3 + n) % 9),
                      'w': 1,
                      if (helpers) 'wb': 'Granjero',
                    }
                  : <String, Object?>{},
        },
        if (helpers) 'hp': 3,
        if (helpers) 'cr': [for (var i = 0; i < 3; i++) {'x': 10}],
      });
    }
  }
  // Lakes with fishing helpers (the case of "several fishers").
  for (var i = 0; i < fishers; i++) {
    builds.add({
      'id': 'l$i',
      'k': 'lago',
      'p': [
        [54, -6 + i * 7, 6, 6]
      ],
      'hp': 3,
      'cr': [for (var k = 0; k < 3; k++) {'x': 10}],
    });
  }
  if (animals) {
    for (var i = 0; i < 4; i++) {
      final barn = i.isOdd;
      builds.add({
        'id': 'a$i',
        'k': barn ? 'establo' : 'gallinero',
        'p': [
          [-12, -6 + i * 8, 5, 4]
        ],
        'hy': 20,
        'an': [
          for (var u = 0; u < 8; u++)
            {
              'u': i * 10 + u,
              's': barn ? ['vaca', 'cabra', 'oveja'][u % 3] : ['gallina', 'pato'][u % 2],
              'a': 3,
            }
        ],
      });
    }
  }
  return {
    'sides': {'e': 2, 'o': 2, 'n': 1, 's': 1},
    'builds': builds,
    'sky': {'d': 40, 'c': night ? 64.0 : 30.0, 'm': night ? 'tormenta' : 'despejado'},
    'res': [
      {'n': 'ilda', 'r': 2, 'q': 1, 'gd': 1}
    ],
  };
}

void main() {
  setUpAll(loadRealFonts);

  final variants = <String, Map<String, Object?>>{
    'todo': _stressTown(),
    'pescadores': _stressTown(crops: false, animals: false, fishers: 4),
    'sin cultivos': _stressTown(crops: false),
    'sin ayudantes': _stressTown(helpers: false),
    'sin animales': _stressTown(animals: false),
    'de día': _stressTown(night: false),
    'vacío': {'sides': {'e': 2, 'o': 2, 'n': 1, 's': 1}, 'builds': [], 'sky': {'d': 40, 'c': 64.0, 'm': 'tormenta'}},
  };
  final rows = <String>[];
  tearDownAll(() {
    // ignore: avoid_print
    print(['', '| caso | huertas | tick host p50/p90 ms | render p50/p90 ms | cuadro p50/p90 ms |', '|---|---|---|---|---|', ...rows].join('\n'));
  });

  for (final v in variants.entries) {
    testWidgets('estrés del pueblo: ${v.key}', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late GameSprites sprites;
      await tester.runAsync(() async {
        sprites = await GameSprites.load(await SpriteCatalog.load());
      });
      final g = GameSettingsController(
          store: InMemoryGameSettingsStore(), initial: const GameSettings());
      var dir = (0.0, 0.0);
      await tester.pumpWidget(EcosApp(
        overrides: [
          sessionEngineProvider.overrideWithValue(sessionEngine(zones: true)),
          profileStoreProvider.overrideWithValue(InMemoryProfileStore(
              zoneProgression.normalize(PlayerProfile(
                  name: 'Ana', classId: 'guerrero', unlockedZone: 1)))),
          sessionClockProvider
              .overrideWithValue(const SessionClock(autoStart: false)),
          gameSpritesProvider.overrideWith((ref) => sprites),
          gameSettingsProvider.overrideWith((ref) => g),
        ],
        home: WorldScreen(moveInput: () => dir),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final c = ProviderScope.containerOf(
              tester.element(find.byType(WorldScreen)))
          .read(sessionControllerProvider.notifier);
      c.session!.town = TownState.fromJson(jsonDecode(jsonEncode(v.value)));
      final sp = c.engine.mapFor(c.session!).spawn;
      c.session!.players[c.localId]!
        ..x = sp.x
        ..y = sp.y;
      c.local
        ..x = sp.x
        ..y = sp.y;
      c.advance(0.05);
      await tester.pump();
      final farms = c.session!.town.builds.where((b) => b.kind.name == 'huerta').length;

      final render = <int>[];
      MapGame.debugRenderTiming = render.add;
      addTearDown(() => MapGame.debugRenderTiming = null);
      // Warm-up, then 15 s of play (host at 20 Hz, frames at 60 Hz),
      // walking around the middle of the town.
      final tick = <int>[], pump = <int>[];
      for (var i = 0; i < 1080; i++) {
        dir = switch ((i ~/ 90) % 4) {
          0 => (1.0, 0.0),
          1 => (0.0, 1.0),
          2 => (-1.0, 0.0),
          _ => (0.0, -1.0),
        };
        if (i == 180) {
          MapGame.debugSections = {};
          SessionEngine.debugRuleTime = {};
          render.clear();
          tick.clear();
          pump.clear();
        }
        if (i % 3 == 0) {
          final sw = Stopwatch()..start();
          c.advance(0.05);
          tick.add(sw.elapsedMicroseconds);
        }
        final sw = Stopwatch()..start();
        await tester.pump(const Duration(microseconds: 16667));
        pump.add(sw.elapsedMicroseconds);
      }
      final rules = SessionEngine.debugRuleTime!;
      SessionEngine.debugRuleTime = null;
      final rs = (rules.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
          .take(20)
          .map((e) => '${e.key} ${(e.value / tick.length / 1000).toStringAsFixed(2)}')
          .join(' · ');
      // ignore: avoid_print
      print('REGLAS ${v.key}: $rs');
      final sec = MapGame.debugSections!;
      MapGame.debugSections = null;
      final frames = render.length;
      final parts =
          (sec.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
              .map((e) => 'hasta ${e.key} ${(e.value / frames / 1000).toStringAsFixed(2)}')
              .join(' · ');
      // ignore: avoid_print
      print('SECCIONES ${v.key}: $parts');
      final t = FrameStats(tick), r = FrameStats(render), p = FrameStats(pump);
      String f(double x) => x.toStringAsFixed(2);
      rows.add('| ${v.key} | $farms | ${f(t.p50)} / ${f(t.p90)} | ${f(r.p50)} / ${f(r.p90)} | ${f(p.p50)} / ${f(p.p90)} |');
    }, tags: ['perf'], timeout: const Timeout(Duration(minutes: 10)));
  }
}
