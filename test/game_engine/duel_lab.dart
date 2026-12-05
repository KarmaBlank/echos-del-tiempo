// Duel simulator for balance work (docs/specs/tournament.md § 12): real
// build templates and a fighter that looks one action ahead.
import 'dart:math' as math;

import 'package:echos_del_tiempo/game_engine/data/ascension_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/build_templates_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/game_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/summoner_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/ascension.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_command.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_state.dart';
import 'package:echos_del_tiempo/game_engine/models/duel.dart';
import 'package:echos_del_tiempo/game_engine/models/item.dart';
import 'package:echos_del_tiempo/game_engine/models/passive_tree.dart';
import 'package:echos_del_tiempo/game_engine/models/player_state.dart';
import 'package:echos_del_tiempo/game_engine/rules/battle_engine.dart';
import 'package:echos_del_tiempo/game_engine/rules/build_template_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/loot_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/mulberry32.dart';

import 'session_test_helpers.dart';

const _catalog = GameCatalog.standard;

/// [t] as a player would have it at [level], with a rolled weapon of its
/// type and the ascension points of its Trials.
BattlePartyMember labFighter(
    String id, BuildTemplate t, int level, int seed, BuildTemplateRules rules) {
  final r = mulberry32(seed);
  final attributes =
      rules.attributesAt(t.classId, t.attributes, math.min(level, 50));
  final target = t.weapons.first;
  final type = rules.weapons.typeOf(target);
  final fits = [
    for (final w in _catalog.weapons.values)
      if (w.classId == t.classId &&
          (type == null || w.type == type) &&
          w.level <= level)
        w
  ]..sort((a, b) => b.level - a.level);
  final all = fits.isNotEmpty
      ? fits
      : ([
          for (final w in _catalog.weapons.values)
            if (w.classId == t.classId && w.level <= level) w
        ]..sort((a, b) => b.level - a.level));
  final base = all[(r() * math.min(2, all.length)).floor()];
  // Summoner templates keep their own tome (the best one at [level]):
  // any other tome would drop the summons.
  final tomes = [
    for (final w in t.weapons)
      if (kSummonerWeapons[w.base] case final d? when d.level <= level) d
  ]..sort((a, b) => b.level - a.level);
  // Before its first tome, a summoner template plays the Apprentice
  // Grimoire (summoner.md § 9).
  final starter = tomes.isEmpty &&
          t.weapons.any((w) => kSummonerWeapons.containsKey(w.base))
      ? _catalog.weapons[kSummonerStarterWeapon]
      : null;
  final weapon = tomes.isNotEmpty ? tomes.first : starter ?? base;
  final item = const LootRules().generate(r,
      itemLevel: level,
      rarity: level >= 40
          ? Rarity.epico
          : level >= 20
              ? Rarity.raro
              : Rarity.magico,
      baseId: weapon.id);
  final trials = BuildTemplateRules.trialsAt(level);
  final nodes = <String>[];
  final asc = trials == 0 ? null : kAscensions[t.ascensionId];
  if (asc != null) {
    var points = trials * AscensionProgress.pointsPerTrial;
    for (final n in t.ascensionOrder) {
      final cost = asc.node(n)?.cost ?? 0;
      if (cost == 0) continue;
      if (cost > points) break;
      points -= cost;
      nodes.add(n);
    }
  }
  return BattlePartyMember(
    id: id,
    name: id,
    build: PlayerBuild(
      classId: t.classId,
      level: level,
      attributes: attributes,
      equippedWeapon: weapon,
      item: item,
      passiveProgress: PlayerPassiveProgress([
        for (final s in rules.timeline(t).steps)
          if (s.level <= level) s.node
      ]),
      ascension: asc == null
          ? AscensionProgress.empty
          : AscensionProgress(id: asc.id, nodes: nodes),
      ultSel: level >= 30 ? t.ultActive : null,
    ),
  );
}

double _share(Combatant c) =>
    c.alive ? math.min(1.2, (c.hp + c.shield) / c.maxHp) : -2;

/// Expected damage still to come from [owner]'s live summons on [foe],
/// as a share of its max HP: each summon's attack, at the duel fraction,
/// for the turns it has left (capped, so Eternal Pact doesn't count 99).
double _summonValue(BattleState s, Combatant owner, Combatant foe) {
  var v = 0.0;
  for (final x in s.summonsWith(owner)) {
    if (!x.alive) continue;
    v += x.attack *
        summonDuelDamage(owner.build?.equippedWeapon.id) * math.min(x.summonTurns, kSummonTurns);
  }
  return v / foe.maxHp;
}

double _score(BattleState s, String id) {
  final me = s.byId(id)!;
  final foe = s.foesOf(me).first;
  double load(Combatant c) =>
      0.006 * c.statuses.values.fold(0, (a, b) => a + b.clamp(0, 10));
  // Summons pay off over the turns they have left: half weight.
  return _share(me) -
      _share(foe) +
      load(foe) -
      load(me) +
      0.5 * (_summonValue(s, me, foe) - _summonValue(s, foe, me)) +
      0.001 * me.ult;
}

/// A whole duel where each fighter tries every action on a copy (with
/// other dice) and takes the best one. [onPick] sees each action taken
/// and [allow] can restrict the options (both for tracing the lab).
DuelState labDuel(BattlePartyMember a, BattlePartyMember b, int seed,
    {void Function(String id, BattleCommand c)? onPick,
    bool Function(String id, BattleCommand c)? allow}) {
  final engine =
      BattleEngine(stats: statsCalc, random: mulberry32(seed * 17 + 3));
  final guess =
      BattleEngine(stats: statsCalc, random: mulberry32(seed * 31 + 7));
  var s = engine.startDuel(a: a, b: b, seed: seed).state;
  for (var i = 0; i < 1500 && !s.ended; i++) {
    final cur = s.current;
    BattleStep? next;
    if (cur != null && cur.alive && cur.isPlayer) {
      final foe = s.foesOf(cur).first.id;
      final options = <(double, BattleCommand)>[];
      for (final c in <BattleCommand>[
        AttackCommand(targetId: foe),
        const DefendCommand(),
        UltimateCommand(targetId: foe),
        for (final k in cur.skillIds) ...[
          SkillCommand(k, targetId: foe),
          if (_catalog.skills[k]?.kind.name == 'heal')
            SkillCommand(k, targetId: cur.id),
        ],
      ]) {
        if (allow != null && !allow(cur.id, c)) continue;
        final out = guess.command(s, cur.id, c);
        if (out != null) options.add((_score(out.state, cur.id), c));
      }
      options.sort((x, y) => y.$1.compareTo(x.$1));
      for (final o in options) {
        next = engine.command(s, cur.id, o.$2);
        if (next != null) {
          onPick?.call(cur.id, o.$2);
          break;
        }
      }
      next ??= engine.timeout(s);
    } else if (cur != null && cur.isSummon) {
      next = engine.enemyTurn(s);
    }
    if (next == null) {
      if (cur != null) s = s.copy()..currentId = null;
      next = engine.nextTurn(s);
    }
    s = next.state;
  }
  return s.duel!;
}
