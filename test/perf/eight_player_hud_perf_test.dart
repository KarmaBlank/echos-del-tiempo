import 'package:echos_del_tiempo/app/app.dart';
import 'package:echos_del_tiempo/core/perf/frame_stats.dart';
import 'package:echos_del_tiempo/core/settings/game_settings.dart';
import 'package:echos_del_tiempo/core/settings/settings_providers.dart';
import 'package:echos_del_tiempo/features/combat/presentation/game_sprites.dart';
import 'package:echos_del_tiempo/features/combat/presentation/sprite_catalog.dart';
import 'package:echos_del_tiempo/features/world/presentation/hud/minimap.dart';
import 'package:echos_del_tiempo/features/world/presentation/hud/world_hud.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_controller.dart';
import 'package:echos_del_tiempo/features/world/presentation/world_screen.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/models/profile_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../features/world/big_room_fixture.dart';
import '../real_fonts.dart';

/// HUD del campo con 8 jugadores (docs/specs/exploration.md §
/// "Rendimiento"): `WorldScreen` real del anfitrión de una sala de 8 por
/// loopback. Cuenta cuántas veces por tick del host se arman el HUD, el
/// minimapa y las cajas del grupo, y mide el cuadro entero (`pump`, modo
/// JIT: sirve para comparar antes / después, no como número absoluto).
///
/// `flutter test test/perf/eight_player_hud_perf_test.dart` imprime la
/// tabla.
const _counted = {'WorldScreen', 'WorldHud', 'Minimap', 'CompactPlayerBox', '_PlayerBox'};

void main() {
  setUpAll(loadRealFonts);

  testWidgets('HUD con 8 jugadores: armados por tick y cuadro',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late List<SessionController> all;
    late GameSprites sprites;
    await tester.runAsync(() async {
      sprites = await GameSprites.load(await SpriteCatalog.load());
      (all, _) = await bigRoom(8);
    });
    addTearDown(() {
      for (final c in all.reversed) {
        if (c.mounted) c.dispose();
      }
    });
    final host = all.first;
    final g = GameSettingsController(
        store: InMemoryGameSettingsStore(), initial: const GameSettings());
    await tester.pumpWidget(EcosApp(
      overrides: [
        sessionEngineProvider.overrideWithValue(host.engine),
        profileStoreProvider.overrideWithValue(InMemoryProfileStore()),
        sessionClockProvider
            .overrideWithValue(const SessionClock(autoStart: false)),
        sessionControllerProvider.overrideWith((ref) => host),
        gameSpritesProvider.overrideWith((ref) => sprites),
        gameSettingsProvider.overrideWith((ref) => g),
      ],
      home: const WorldScreen(),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(host.view!.mode, SessionMode.field);
    expect(host.view!.session.playerList.length, 8);
    // Sin batallas en la medición.
    host.session!.mission!.enemies.removeWhere((e) => !e.boss && !e.elite);

    final counts = <String, int>{};
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    final pump = <int>[];
    var ticks = 0;
    Future<void> run(int frames, {required bool measure}) async {
      debugOnRebuildDirtyWidget = measure
          ? (e, _) {
              final n = e.widget.runtimeType.toString();
              if (_counted.contains(n)) counts[n] = (counts[n] ?? 0) + 1;
            }
          : null;
      for (var i = 0; i < frames; i++) {
        // Host a 20 Hz (cada 3 cuadros de 60 Hz); los compañeros
        // caminan medio segundo y se quedan quietos el otro medio.
        if (i % 3 == 0) {
          for (final p in host.session!.playerList) {
            if (p.id == host.localId || (i ~/ 30).isOdd) continue;
            p.x += (i ~/ 60).isEven ? 2 : -2;
          }
          host.advance(0.05);
          if (measure) ticks++;
        }
        final sw = Stopwatch()..start();
        await tester.pump(const Duration(microseconds: 16667));
        if (measure) pump.add(sw.elapsedMicroseconds);
      }
      debugOnRebuildDirtyWidget = null;
    }

    await run(60, measure: false);
    final measured = CompactPlayerBox.debugMeasureCount;
    final painted = Minimap.debugPaintCount;
    await run(360, measure: true);
    final measures = CompactPlayerBox.debugMeasureCount - measured;
    final paints = Minimap.debugPaintCount - painted;
    final f = FrameStats(pump);
    String per(String n) => ((counts[n] ?? 0) / ticks).toStringAsFixed(2);
    // ignore: avoid_print
    print('\n=== HUD con 8 jugadores ($ticks ticks, ${pump.length} cuadros)'
        ' ===\n'
        '  armados por tick: WorldScreen ${per('WorldScreen')}'
        ' · WorldHud ${per('WorldHud')} · Minimap ${per('Minimap')}'
        ' · CompactPlayerBox ${per('CompactPlayerBox')}'
        ' · _PlayerBox ${per('_PlayerBox')}\n'
        '  minimapa dibujado por tick: '
        '${(paints / ticks).toStringAsFixed(2)}\n'
        '  medidas de texto de las cajas por tick: '
        '${(measures / ticks).toStringAsFixed(2)}\n'
        '  cuadro (pump): ${f.summary}');
    // Presupuestos generosos (JIT, máquinas lentas): solo atrapan
    // regresiones grandes (el HUD armándose varias veces por tick o las
    // cajas del grupo armándose todas en cada tick).
    expect((counts['WorldHud'] ?? 0) / ticks, lessThanOrEqualTo(2));
    expect((counts['CompactPlayerBox'] ?? 0) / ticks, lessThanOrEqualTo(8));
    expect(f.p50, lessThan(60));
    expect(tester.takeException(), isNull);
    // Sin avisos pendientes al terminar.
    await tester.pump(const Duration(seconds: 30));
  });
}
