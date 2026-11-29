@Tags(['perf'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/rules/mine_work_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/mining_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// Cost of the miners of one world (mining_smithing.md § 1.7). The host
/// runs them all, however many players are in the room.
MineLevelState _hire(MineLevel lvl, int n) {
  var st = const MineLevelState(station: true);
  for (var i = 0; i < n; i++) {
    final (x, y) = MineWorkRules.minerSpawn(lvl, st);
    st = st.copyWith(miners: [...st.miners, MinerState(x, y, tier: 4)]);
  }
  return st;
}

void main() {
  final step = MiningRules.t.d('minerStepSec');

  for (final perLevel in const [1, 3, 6, 12]) {
    test('one mine, $perLevel miners on each level: 4 minutes', () {
      final lvls = [
        for (var l = 0; l < MiningRules.levels; l++)
          MiningRules.level(MiningRules.placeOf(kBosque, 0, l),
              worldId: 'w1')!,
      ];
      final sts = [for (final l in lvls) _hire(l, perLevel)];
      final rss0 = ProcessInfo.currentRss;
      final times = <int>[];
      var peakJson = 0;
      for (var now = step; now < 240; now += step) {
        final sw = Stopwatch()..start();
        for (var i = 0; i < lvls.length; i++) {
          sts[i] = MineWorkRules.minerStep(lvls[i], sts[i], now, () => 0.5);
        }
        times.add(sw.elapsedMicroseconds);
        for (var i = 0; i < sts.length; i++) {
          // Unloaded at once, so work never stops on a full cart.
          if (sts[i].cart.phase != CartPhase.mine) {
            sts[i] = sts[i].copyWith(cart: const MineCart());
          }
        }
      }
      for (final st in sts) {
        peakJson += jsonEncode(st.toJson()).length;
      }
      times.sort();
      final total = perLevel * lvls.length;
      // ignore: avoid_print
      print('MINERS total=$total avg=${times.reduce((a, b) => a + b) ~/ times.length}us '
          'p99=${times[times.length * 99 ~/ 100]}us max=${times.last}us '
          'state=${(peakJson / 1024).toStringAsFixed(1)}KB '
          'rss+${((ProcessInfo.currentRss - rss0) / 1048576).toStringAsFixed(1)}MB '
          'dug=${sts.map((s) => s.dug.length).toList()}');
      expect(sts.every((s) => s.miners.length == perLevel), isTrue,
          reason: 'no miner is ever lost');
    });
  }

  test('level cache: worked levels beyond its limit', () {
    final places = [
      for (final b in kBiomeBases.keys)
        for (var i = 0; i < 4; i++)
          for (var l = 0; l < MiningRules.levels; l++)
            MiningRules.placeOf(b, i, l),
    ].where((p) => MiningRules.parse(p) != null).toList();
    for (final n in const [4, 24, 25, 26, 40]) {
      if (n > places.length) continue;
      for (final p in places.take(n)) {
        MiningRules.level(p, worldId: 'cache$n');
      }
      final rss0 = ProcessInfo.currentRss;
      final sw = Stopwatch()..start();
      const rounds = 10;
      for (var r = 0; r < rounds; r++) {
        for (final p in places.take(n)) {
          MiningRules.level(p, worldId: 'cache$n');
        }
      }
      // ignore: avoid_print
      print('CACHE levels=$n of ${places.length} '
          'perStep=${sw.elapsedMicroseconds ~/ rounds}us '
          'rss+${((ProcessInfo.currentRss - rss0) / 1048576).toStringAsFixed(1)}MB');
    }
  });

  test('why they stop: a full cart nobody unloads, and no veins left', () {
    final lvl = MiningRules.level(MiningRules.placeOf(kBosque, 0, 0),
        worldId: 'w1')!;
    var st = _hire(lvl, 3);
    var now = 0.0;
    while (st.cart.phase == CartPhase.mine && now < 900) {
      now += step;
      st = MineWorkRules.minerStep(lvl, st, now, () => 0.5);
    }
    // ignore: avoid_print
    print('STOP cart full after ${now.round()}s');
    var auto = _hire(lvl, 3);
    now = 0;
    var last = 0.0;
    while (now < 900) {
      now += step;
      final dug = auto.dug.length;
      auto = MineWorkRules.minerStep(lvl, auto, now, () => 0.5);
      if (auto.dug.length != dug) last = now;
      if (auto.cart.phase != CartPhase.mine) {
        auto = auto.copyWith(cart: const MineCart());
      }
    }
    // ignore: avoid_print
    print('STOP no reachable vein after ${last.round()}s, '
        'waiting to regrow=${auto.regrow.length}');
  });
}
