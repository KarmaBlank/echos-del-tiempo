// Summoner balance (docs/specs/summoner.md § 8): the Maga's summoner
// template against every other template in lookahead duels, next to the
// other Maga templates, plus a damage-per-turn proxy against enemies.
//
// Slow: run it on its own with
//   flutter test test/game_engine/summoner_balance_test.dart --tags perf -r expanded
// SUMMONER_SIM_N sets the duels per pair and level (default 200);
// SUMMONER_SIM_LEVELS a comma list of levels (default 1,5,10,20,30,50).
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

/// The three summoner archetypes (summoner.md § 9); the ones missing
/// from the templates file are skipped.
const _summoners = [
  'mag_invocador',
  'mag_invocador_dano',
  'mag_invocador_soporte',
];
final _levels = [
  for (final x in (Platform.environment['SUMMONER_SIM_LEVELS'] ??
          '1,5,10,20,30,50')
      .split(','))
    if (int.tryParse(x.trim()) case final l?) l
];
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
///
/// With [survival], the player is not healed back: returns instead the
/// own turns survived (up to [turns]).
double _damagePerTurn(BuildTemplate t, int level, BuildTemplateRules rules,
    {int seeds = 20, int turns = 10, bool survival = false}) {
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
    for (var i = 0;
        i < 4000 && mine < turns && !s.ended && s.byId('p1')!.alive;
        i++) {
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
      // Enemies never fall; the player only in [survival].
      for (final c in [...s.enemies, if (!survival) ...s.party]) {
        c.hp = c.maxHp;
      }
    }
    total += survival ? mine : sum / turns;
  }
  return total / seeds;
}

String _pct(double x) => '${(x * 100).toStringAsFixed(1)}%';

void main() {
  test('summoners vs the other templates (duels), damage and survival', () {
    final all = installBuildTemplates();
    final rules = BuildTemplateRules(progression);
    final mine = [
      for (final id in _summoners)
        if (all.where((t) => t.id == id).firstOrNull case final t?) t
    ];
    final others = [
      for (final t in all)
        if (!_summoners.contains(t.id)) t
    ];
    // SUMMONER_SIM_ONLY=1: only the summoners' duel rows (quick tuning).
    final only = Platform.environment['SUMMONER_SIM_ONLY'] == '1';
    final mages = [
      if (!only)
        for (final t in others)
          if (t.classId == 'maga') t
    ];
    final out = StringBuffer('duels per pair and level: $_n\n');
    for (final level in _levels) {
      final rows = <(String, double)>[
        for (final m in mine) (m.id, _winRate(m, others, level, rules)),
        for (final m in mages)
          (m.id, _winRate(m, [for (final t in others) if (t != m) t], level, rules)),
      ];
      final avg = mages.isEmpty
          ? 0.0
          : rows.skip(mine.length).fold(0.0, (a, r) => a + r.$2) /
              mages.length;
      out.writeln('level $level  (other mages avg ${_pct(avg)})');
      for (final r in rows) {
        final d = mages.isEmpty ? '' : '  (${((r.$2 - avg) * 100).toStringAsFixed(1)})';
        out.writeln('  ${r.$1.padRight(22)} ${_pct(r.$2)}$d');
      }
    }
    for (final level in only ? const <int>[] : _levels) {
      out.writeln('level $level: damage per turn vs 3 enemies | own turns survived (of 20)');
      for (final t in [...mine, ...mages]) {
        final dmg = _damagePerTurn(t, level, rules);
        final live =
            _damagePerTurn(t, level, rules, turns: 20, survival: true);
        out.writeln('  ${t.id.padRight(22)} ${dmg.toStringAsFixed(0).padLeft(5)} | ${live.toStringAsFixed(1)}');
      }
    }
    // ignore: avoid_print
    print(out);
  }, timeout: Timeout.none);
}
