// Summoner balance (docs/specs/summoner.md § 8): the Maga's summoner
// template against every other template in lookahead duels, next to the
// other Maga templates, plus a damage-per-turn proxy against enemies.
//
// Slow: run it on its own with
//   flutter test test/game_engine/summoner_balance_test.dart --tags perf -r expanded
// SUMMONER_SIM_N sets the duels per pair and level (default 200).
@Tags(['perf'])
library;

import 'dart:io';

import 'package:echos_del_tiempo/game_engine/data/build_templates_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/game_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_command.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_event.dart';
import 'package:echos_del_tiempo/game_engine/rules/battle_engine.dart';
import 'package:echos_del_tiempo/game_engine/rules/build_template_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/mulberry32.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/build_templates_fixture.dart';
import 'duel_lab.dart';
import 'session_test_helpers.dart';

const _summoner = 'mag_invocador';
const _levels = [30, 50];
final _n = int.tryParse(Platform.environment['SUMMONER_SIM_N'] ?? '') ?? 200;
const _catalog = GameCatalog.standard;

/// Win rate of [me] against every template in [pool] at [level].
double _winRate(BuildTemplate me, List<BuildTemplate> pool, int level,
    BuildTemplateRules rules) {
  var wins = 0, total = 0;
  for (final foe in pool) {
    for (var i = 0; i < _n; i++) {
      final seed = 1000 + i;
      // Alternate sides so who acts first doesn't skew the result.
      final mineFirst = i.isEven;
      final mine = labFighter(
          mineFirst ? 'a' : 'b', me, level, seed * 2 + 1, rules);
      final theirs = labFighter(
          mineFirst ? 'b' : 'a', foe, level, seed * 2 + 2, rules);
      final d = mineFirst
          ? labDuel(mine, theirs, seed)
          : labDuel(theirs, mine, seed);
      total++;
      if (d.winner == mine.id) wins++;
    }
  }
  return wins / total;
}

/// Damage to enemies per own turn over [turns] turns, solo against 3
/// enemies that are healed back after every step (summons included).
/// Each turn tries every action on a copy and takes the one with the
/// most damage, valuing each own summon alive at 1.5 of its attack.
double _damagePerTurn(BuildTemplate t, int level, BuildTemplateRules rules,
    {int seeds = 20, int turns = 10}) {
  var total = 0.0;
  for (var seed = 1; seed <= seeds; seed++) {
    final engine =
        BattleEngine(stats: statsCalc, random: mulberry32(seed * 13 + 5));
    final guess =
        BattleEngine(stats: statsCalc, random: mulberry32(seed * 29 + 1));
    final me = labFighter('p1', t, level, seed, rules);
    var s = engine.start(
        party: [me], enemyTypes: ['golem', 'golem', 'golem']).state;
    final foes = {for (final e in s.enemies) e.id};
    int dealt(BattleStep x) => x.events
        .whereType<DamageEvent>()
        .where((e) => foes.contains(e.targetId))
        .fold(0, (a, e) => a + e.amount);
    double value(BattleStep x) =>
        dealt(x) +
        1.5 *
            x.state.summons
                .where((q) => q.alive && q.summonOwner == 'p1')
                .fold(0, (a, q) => a + q.attack);
    var mine = 0, sum = 0;
    for (var i = 0; i < 4000 && mine < turns && !s.ended; i++) {
      final cur = s.current;
      BattleStep? next;
      if (cur != null && cur.alive && cur.isPlayer && !cur.isSummon) {
        final foe = s.enemies.firstWhere((e) => e.alive).id;
        final options = <(double, BattleCommand)>[];
        for (final c in <BattleCommand>[
          AttackCommand(targetId: foe),
          UltimateCommand(targetId: foe),
          for (final k in cur.skillIds)
            if (_catalog.skills[k]?.kind.name != 'heal')
              SkillCommand(k, targetId: foe),
        ]) {
          final out = guess.command(s, cur.id, c);
          if (out != null) options.add((value(out), c));
        }
        options.sort((x, y) => y.$1.compareTo(x.$1));
        for (final o in options) {
          next = engine.command(s, cur.id, o.$2);
          if (next != null) break;
        }
        next ??= engine.timeout(s);
        mine++;
      } else if (cur != null && !cur.isPlayer) {
        next = engine.enemyTurn(s);
      }
      if (next == null) {
        if (cur != null) s = s.copy()..currentId = null;
        next = engine.nextTurn(s);
      }
      sum += dealt(next);
      s = next.state;
      // Nobody falls: this measures damage, not survival.
      for (final c in [...s.enemies, ...s.party]) {
        c.hp = c.maxHp;
      }
    }
    total += sum / turns;
  }
  return total / seeds;
}

void main() {
  test('summoner vs the other templates (duels) and damage per turn', () {
    final all = installBuildTemplates();
    final rules = BuildTemplateRules(progression);
    final me = all.firstWhere((t) => t.id == _summoner);
    final others = [for (final t in all) if (t.id != _summoner) t];
    // SUMMONER_SIM_ONLY=1: only the summoner's duel row (quick tuning).
    final only = Platform.environment['SUMMONER_SIM_ONLY'] == '1';
    final mages = [
      if (!only)
        for (final t in others)
          if (t.classId == 'maga') t
    ];
    final out = StringBuffer('duels per pair and level: $_n\n');
    for (final level in _levels) {
      final rows = <(String, double)>[
        (me.id, _winRate(me, others, level, rules)),
        for (final m in mages)
          (m.id, _winRate(m, [for (final t in others) if (t != m) t], level, rules)),
      ];
      final avg = mages.isEmpty
          ? 0.0
          : rows.skip(1).fold(0.0, (a, r) => a + r.$2) / mages.length;
      out.writeln('level $level  (other mages avg ${(avg * 100).toStringAsFixed(1)}%)');
      for (final r in rows) {
        out.writeln('  ${r.$1.padRight(16)} ${(r.$2 * 100).toStringAsFixed(1)}%');
      }
    }
    for (final level in only ? const <int>[] : _levels) {
      out.writeln('damage per turn vs 3 enemies, level $level');
      for (final t in [me, ...mages]) {
        out.writeln(
            '  ${t.id.padRight(16)} ${_damagePerTurn(t, level, rules).toStringAsFixed(0)}');
      }
    }
    // ignore: avoid_print
    print(out);
  }, timeout: Timeout.none);
}
