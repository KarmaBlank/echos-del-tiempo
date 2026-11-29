@Tags(['perf'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:echos_del_tiempo/features/world/presentation/session_controller.dart';
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/profile_store.dart';
import 'package:echos_del_tiempo/game_engine/rules/mining_rules.dart';
import 'package:echos_del_tiempo/netcode/contracts/net_session.dart';
import 'package:echos_del_tiempo/netcode/loopback/loopback_net_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../game_engine/session_test_helpers.dart';

/// Miners in co-op (mining_smithing.md § 1.7) through the real protocol
/// in one process: every player with all their miners.
void main() {
  for (final players in const [1, 4, 8]) {
    test('$players players with all their miners: 10 minutes', () async {
      final hub = LoopbackHub();
      String? code;
      final all = <SessionController>[];
      PlayerProfile profile(int i) => newProfile('J$i', 'guerrero')
          .copyWith(level: 40, credits: 100000, unlockedZone: 2);
      for (var i = 0; i < players; i++) {
        final net = LoopbackNetSession(hub);
        await net.connect(SessionConfig(
            profile: profile(i), roomCode: code));
        code ??= net.roomCode;
        final c = SessionController(
          engine: sessionEngine(zones: true),
          store: InMemoryProfileStore(profile(i)),
          clock: const SessionClock(autoStart: false),
          net: net,
        );
        all.add(c);
        await c.start();
      }
      final host = all.first;
      Future<void> tick(double dt) async {
        for (final c in all.skip(1)) {
          c.advance(dt);
        }
        await pumpEventQueue();
        host.advance(dt);
        await pumpEventQueue();
      }

      await tick(0.05);
      expect(host.travelPlace(kBosque), isTrue);
      await tick(0.05);
      expect(host.travelMine(0), isTrue);
      host.debugTown((t) => t.copyWith(mines: {
            for (var l = 0; l < MiningRules.levels; l++)
              MiningRules.placeOf(kBosque, 0, l):
                  const MineLevelState(station: true)
          }));
      for (var k = 0; k < 5; k++) {
        await tick(0.05);
      }
      // One more than allowed: the host refuses it.
      for (var k = 0; k <= MiningRules.t.i('minerMax'); k++) {
        for (final c in all) {
          c.hireMiner();
          await tick(0.05);
        }
      }
      final total = players * MiningRules.t.i('minerMax');
      int count(SessionController c) =>
          c.town.mines.values.fold(0, (a, s) => a + s.miners.length);
      expect(count(host), total);

      final rss = <int>[];
      final times = <int>[];
      for (var i = 0; i < 6000; i++) {
        for (final c in all.skip(1)) {
          c.advance(0.1);
        }
        await pumpEventQueue();
        final sw = Stopwatch()..start();
        host.advance(0.1);
        times.add(sw.elapsedMicroseconds);
        await pumpEventQueue();
        if (i % 1000 == 0) {
          rss.add(ProcessInfo.currentRss ~/ 1048576);
          // Unloaded, so nobody ends up waiting for a cart.
          host.debugTown((t) => t.copyWith(mines: {
                for (final e in t.mines.entries)
                  e.key: e.value.copyWith(cart: const MineCart())
              }));
        }
      }
      rss.add(ProcessInfo.currentRss ~/ 1048576);
      for (var k = 0; k < 20; k++) {
        await tick(0.05);
      }
      times.sort();
      // ignore: avoid_print
      print('COOP players=$players miners=${count(host)} '
          'hostTick avg=${times.reduce((a, b) => a + b) ~/ times.length}us '
          'p99=${times[times.length * 99 ~/ 100]}us max=${times.last}us '
          'mines=${(jsonEncode(minesToJson(host.town.mines)).length / 1024).toStringAsFixed(1)}KB '
          'rssMB=$rss '
          'perLevel=${[for (final s in host.town.mines.values) s.miners.length]}');
      for (final c in all) {
        expect(count(c), total, reason: 'every player sees every miner');
        expect(
            {
              for (final s in c.town.mines.values)
                for (final m in s.miners) m.id
            }.length,
            total);
      }
      for (final c in all.reversed) {
        c.dispose();
      }
    }, timeout: const Timeout(Duration(minutes: 8)));
  }
}
