// Solo player with hired miners can still break blocks (bug 03/12/2026).
import 'package:echos_del_tiempo/features/world/presentation/session_controller.dart';
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/mine_state.dart';
import 'package:echos_del_tiempo/game_engine/data/mine_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/profile_store.dart';
import 'package:echos_del_tiempo/game_engine/rules/mining_rules.dart';
import 'package:echos_del_tiempo/netcode/contracts/net_session.dart';
import 'package:echos_del_tiempo/netcode/loopback/loopback_net_session.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../game_engine/session_test_helpers.dart';

void main() {
  for (final (hired, back) in const [(0, false), (3, false), (3, true)]) {
    test('solo con $hired mineros (vuelve=$back): el pico rompe el bloque', () async {
      final p = newProfile('J0', 'guerrero')
          .copyWith(level: 40, credits: 100000, unlockedZone: 2);
      final net = LoopbackNetSession(LoopbackHub());
      await net.connect(SessionConfig(profile: p));
      final c = SessionController(
        engine: sessionEngine(zones: true, freeMovement: true, groundLoot: true),
        store: InMemoryProfileStore(p),
        clock: const SessionClock(autoStart: false),
        net: net,
      );
      await c.start();
      Future<void> tick(double dt) async {
        c.advance(dt);
        await pumpEventQueue();
      }

      await tick(0.05);
      expect(c.travelPlace(kBosque), isTrue);
      await tick(0.05);
      expect(c.travelMine(0), isTrue);
      await tick(0.05);
      final place = c.session!.place!;
      c.debugTown((t) => t.withMine(
          place, t.mine(place).copyWith(station: true)));
      await tick(0.05);
      for (var k = 0; k < hired; k++) {
        c.hireMiner();
        await tick(0.05);
      }
      expect(c.town.mine(place).miners.length, hired);
      for (var k = 0; k < 1800; k++) {
        await tick(0.1);
      }
      if (back) {
        // Swing once here, leave the mine and come back later.
        c.mineSwing();
        await tick(0.1);
        expect(c.travelPlace(kBosque), isTrue);
        for (var k = 0; k < 300; k++) {
          await tick(0.1);
        }
        expect(c.travelMine(0), isTrue);
        await tick(0.1);
      }
      final lvl = c.mineLevel!;
      final tool = MiningRules.tool(c.session!.players[c.localId]!.profile);
      bool open(int x, int y) =>
          MiningRules.tileAt(lvl, c.mineState, x, y) == Tile.floor;
      // A floor tile with plain rock right below it and floor all around.
      final (fx, fy) = [
        for (var y = 2; y < lvl.height - 3; y++)
          for (var x = 2; x < lvl.width - 2; x++)
            if (open(x, y) &&
                open(x - 1, y) &&
                open(x + 1, y) &&
                open(x, y - 1) &&
                MiningRules.tileAt(lvl, c.mineState, x, y + 1) == Tile.wall &&
                MiningRules.cannotBreak(Tile.wall, lvl.level, tool) == null)
              (x, y)
      ].first;
      c.teleport((fx + 0.5) * 16, (fy + 0.5) * 16);
      for (var k = 0; k < 4; k++) {
        await tick(0.05);
      }
      final target = c.mineTarget;
      final code = MiningRules.tileAt(lvl, c.mineState, target.$1, target.$2);
      expect(MiningRules.cannotBreak(code, lvl.level, MiningRules.tool(c.session!.players[c.localId]!.profile)), isNull, reason: '$code at $target from ($fx,$fy) player=${c.session!.players[c.localId]!.x ~/ 16},${c.session!.players[c.localId]!.y ~/ 16} below=${MiningRules.tileAt(lvl, c.mineState, fx, fy + 1)}');
      var sent = 0;
      for (var i = 0; i < 200; i++) {
        if (c.mineTarget != target) break;
        if (MiningRules.tileAt(lvl, c.mineState, target.$1, target.$2) != code) {
          break;
        }
        if (c.mineSwing()) sent++;
        await tick(0.1);
      }
      expect(MiningRules.tileAt(lvl, c.mineState, target.$1, target.$2),
          isNot(code), reason: 'golpes enviados: $sent');
      c.dispose();
    });
  }
}
