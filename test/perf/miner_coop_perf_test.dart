@Tags(['perf'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:echos_del_tiempo/features/world/presentation/session_controller.dart';
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/profile_store.dart';
import 'package:echos_del_tiempo/game_engine/rules/mine_work_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/mining_rules.dart';
import 'package:echos_del_tiempo/netcode/contracts/net_session.dart';
import 'package:echos_del_tiempo/netcode/loopback/loopback_net_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../game_engine/session_test_helpers.dart';

/// Miners in co-op (mining_smithing.md § 1.7) through the real protocol
/// in one process: every player with all their miners.
void main() {
  // The limit is per mine: 4 players, each with 3 miners in [n] mines.
  for (final n in const [1, 4, 12]) {
    test('4 connected players, miners in $n mines: 2 minutes', () async {
      final hub = LoopbackHub();
      String? code;
      final all = <SessionController>[];
      for (var i = 0; i < 4; i++) {
        final p = newProfile('J$i', 'guerrero').copyWith(level: 40);
        final net = LoopbackNetSession(hub);
        await net.connect(SessionConfig(profile: p, roomCode: code));
        code ??= net.roomCode;
        final c = SessionController(
          engine: sessionEngine(zones: true),
          store: InMemoryProfileStore(p),
          clock: const SessionClock(autoStart: false),
          net: net,
        );
        all.add(c);
        await c.start();
      }
      final host = all.first;
      final places = [
        for (final b in kBiomeBases.keys)
          for (var i = 0; i < 8; i++)
            if (MiningRules.parse(MiningRules.placeOf(b, i)) != null) (b, i),
      ].take(n);
      final mines = <String, MineLevelState>{};
      for (final (b, i) in places) {
        for (var l = 0; l < MiningRules.levels; l++) {
          final place = MiningRules.placeOf(b, i, l);
          final lvl =
              MiningRules.level(place, worldId: host.session!.worldId)!;
          var st = const MineLevelState(station: true);
          for (var k = 0; l == 0 && k < 12; k++) {
            final (x, y) = MineWorkRules.minerSpawn(lvl, st);
            st = st.copyWith(miners: [
              ...st.miners,
              MinerState(x, y, tier: 4, owner: 'J${k ~/ 3}')
            ]);
          }
          mines[place] = st;
        }
      }
      host.debugTown((t) => t.copyWith(mines: mines));
      final times = <int>[], guestTimes = <int>[];
      for (var i = 0; i < 2400; i++) {
        final g = Stopwatch()..start();
        all[1].advance(0.05);
        await pumpEventQueue();
        guestTimes.add(g.elapsedMicroseconds);
        final sw = Stopwatch()..start();
        host.advance(0.05);
        times.add(sw.elapsedMicroseconds);
        await pumpEventQueue();
      }
      times.sort();
      guestTimes.sort();
      String stats(List<int> t) =>
          'avg=${t.reduce((a, b) => a + b) ~/ t.length}us '
          'p99=${t[t.length * 99 ~/ 100]}us '
          'p999=${t[t.length * 999 ~/ 1000]}us max=${t.last}us';
      // ignore: avoid_print
      print('COOPMINES mines=$n miners=${12 * n} host ${stats(times)} '
          '| guest ${stats(guestTimes)} | state='
          '${(jsonEncode(minesToJson(host.town.mines)).length / 1024).toStringAsFixed(1)}KB');
      int count(SessionController c) =>
          c.town.mines.values.fold(0, (a, s) => a + s.miners.length);
      expect(count(host), 12 * n);
      expect(count(all[1]), 12 * n);
      for (final c in all.reversed) {
        c.dispose();
      }
    }, timeout: const Timeout(Duration(minutes: 8)));
  }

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
