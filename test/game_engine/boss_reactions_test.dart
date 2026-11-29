import 'dart:convert';

import 'package:echos_del_tiempo/game_engine/data/classes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/tuning_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/weapons_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/zone_bosses_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/abyss.dart';
import 'package:echos_del_tiempo/game_engine/models/attributes.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_command.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_event.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_state.dart';
import 'package:echos_del_tiempo/game_engine/models/passive_tree.dart';
import 'package:echos_del_tiempo/game_engine/models/player_state.dart';
import 'package:echos_del_tiempo/game_engine/models/status.dart';
import 'package:echos_del_tiempo/game_engine/rules/abyss_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/battle_engine.dart';
import 'package:echos_del_tiempo/game_engine/rules/passive_tree_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/stats_calculator.dart';
import 'package:echos_del_tiempo/game_engine/serialization/json_read.dart';
import 'package:echos_del_tiempo/game_engine/serialization/session_json.dart';
import 'package:flutter_test/flutter_test.dart';

// Rey Limo answers what the party does (docs/specs/bosses.md § 2.1).

const _json = SessionJson();

const _tree = PassiveTreeCatalog(
  nodes: {
    's_gue': PassiveNode(id: 's_gue', x: 0, y: 0, name: 'Inicio', kind: 'st', effects: {}, links: []),
  },
  startNodeByClass: {'guerrero': 's_gue'},
  exclusions: {},
);

BattleEngine _engine() => BattleEngine(
    stats: const StatsCalculator(
        classes: kClasses, treeRules: PassiveTreeRules(_tree)),
    random: () => 0.99);

BattleState _start(BattleEngine e, int players, {bool phased = true, TurnRule rule = TurnRule.velocidad}) {
  final cls = kClasses['guerrero']!;
  final s = e.start(party: [
    for (var i = 1; i <= players; i++)
      BattlePartyMember(
        id: 'p$i',
        name: 'P$i',
        build: PlayerBuild(
          classId: 'guerrero',
          level: 1,
          attributes: PlayerAttributes.base(cls.baseAttributes),
          equippedWeapon: kWeapons[cls.startWeaponId]!,
        ),
      ),
  ], enemyTypes: const ['reyLimo'], turnRule: rule).state;
  for (final p in s.party) {
    p
      ..maxHp = 99999
      ..hp = 99999;
  }
  s.enemies.first
    ..maxHp = 9999999
    ..hp = 9999999;
  if (phased) s.enemies.first.phase = 1;
  return s;
}

BattleStep _boss(BattleEngine e, BattleState s,
    {Set<String> guarding = const {}}) {
  final c = s.copy()..currentId = 'e0';
  c.enemies.first.ult = 0;
  for (final p in c.party) {
    p.defending = guarding.contains(p.id);
  }
  return e.enemyTurn(c)!;
}

BattleState _attack(BattleEngine e, BattleState s, String id, int times) {
  for (var i = 0; i < times; i++) {
    s = e
        .command(s.copy()..currentId = id, id, const AttackCommand(targetId: 'e0'))!
        .state;
  }
  return s;
}

BattleState _pending(BattleState s, BossReaction r, {String? focus}) =>
    s.copy()
      ..enemies.first.react = r.index + 1
      ..enemies.first.reactFocus = focus;

int _damageTo(BattleStep s, String id) => s.events
    .whereType<DamageEvent>()
    .where((x) => x.targetId == id)
    .fold(0, (a, x) => a + x.amount);

void main() {
  final t = tuning(TuningId.bosses);
  final d = zoneBossOf('reyLimo')!;

  test('keeps defending → Marea Envolvente, announced, guard is useless', () {
    final e = _engine();
    const all = {'p1', 'p2'};
    var s = _boss(e, _start(e, 2), guarding: all).state;
    expect(s.enemies.first.reactGuards, 1);
    // 2nd plain attack: the count is full, but the wave is next and stays.
    var step = _boss(e, s, guarding: all);
    expect(step.state.enemies.first.react, 0);
    expect(AbyssRules.nextMove(d, step.state.enemies.first).label, 'Ola Ácida');
    // The wave leaves a plain attack next: that one becomes the answer.
    step = _boss(e, step.state, guarding: all);
    s = step.state;
    expect(s.enemies.first.react, BossReaction.guard.index + 1);
    expect(AbyssRules.nextMove(d, s.enemies.first).labelKey, endsWith('marea_envolvente'));
    expect(
        step.events
            .whereType<BossMechanicEvent>()
            .where((x) => x.phase == BossMechanicPhase.abyssTelegraph),
        hasLength(1));
    final open = _boss(e, s);
    final braced = _boss(e, s, guarding: all);
    expect(_damageTo(braced, 'p1'), _damageTo(open, 'p1'));
    expect(braced.state.party.first.defending, isTrue);
    expect(open.state.enemies.first.react, 0);
    expect(open.state.enemies.first.reactCooldown, t.i('reactCooldown'));
  });

  test('defending an announced hit never counts; one attacker breaks it', () {
    final e = _engine();
    const all = {'p1', 'p2'};
    var s = _start(e, 2);
    s = _boss(e, s).state;
    s = _boss(e, s).state;
    s = _boss(e, s, guarding: all).state; // The wave.
    expect(s.enemies.first.reactGuards, 0);
    s = _boss(e, s, guarding: all).state;
    expect(s.enemies.first.reactGuards, 1);
    s = _boss(e, s, guarding: {'p1'}).state;
    expect(s.enemies.first.reactGuards, 0);
  });

  test('heavy healing → Baba Corrosiva; Defender stops its poison', () {
    final e = _engine();
    final s0 = _start(e, 2);
    s0.enemies.first.reactHealed = (2 * 99999 * t.d('reactHeal')).ceil() - 1;
    expect(_boss(e, s0).state.enemies.first.react, 0);
    s0.enemies.first.reactHealed++;
    final s = _boss(e, s0).state;
    expect(s.enemies.first.react, BossReaction.heal.index + 1);
    expect(s.enemies.first.reactHealed, 0);
    final hit = _boss(e, s, guarding: {'p1'}).state;
    expect(hit.party[0].stacks(StatusKind.poison), 0);
    expect(hit.party[1].stacks(StatusKind.poison), greaterThan(0));
  });

  for (final n in [1, 4]) {
    test('the same attack over and over → Rebote de Gel ($n players)', () {
      final e = _engine();
      final below = _attack(e, _start(e, n), 'p1', t.i('reactRepeat') - 1);
      expect(_boss(e, below).state.enemies.first.react, 0);
      final s = _boss(e, _attack(e, below, 'p1', 1)).state;
      expect(s.enemies.first.react, BossReaction.repeat.index + 1);
      expect(s.enemies.first.reactFocus, 'p1');
      final hit = _boss(e, s);
      expect(_damageTo(hit, 'p1'), greaterThan(0));
      for (var i = 2; i <= n; i++) {
        expect(_damageTo(hit, 'p$i'), 0);
      }
      expect(hit.state.party.first.repeatCount, 0);
      expect(_damageTo(_boss(e, s, guarding: {'p1'}), 'p1'),
          lessThan(_damageTo(hit, 'p1')));
    });
  }

  test('in a group the same player is not picked twice; alone, yes', () {
    final e = _engine();
    for (final (n, picked) in [(2, false), (1, true)]) {
      final s = _start(e, n);
      s.enemies.first.reactLast = 'p1';
      s.party.first
        ..repeatId = 'attack'
        ..repeatCount = 99;
      expect(_boss(e, s).state.enemies.first.react > 0, picked);
    }
  });

  test('taunt takes the rebound and is spent; protect covers it', () {
    final e = _engine();
    final s = _pending(_start(e, 3), BossReaction.repeat, focus: 'p1');
    s.party[1].taunt = 2;
    final taunted = _boss(e, s);
    expect(_damageTo(taunted, 'p1'), 0);
    expect(_damageTo(taunted, 'p2'), greaterThan(0));
    expect(taunted.state.party[1].taunt, 1);
    s.party[2].protecting = true;
    final covered = _boss(e, s);
    expect(_damageTo(covered, 'p2'), 0);
    expect(_damageTo(covered, 'p3'), greaterThan(0));
  });

  test('a fallen target: a plain attack on someone else', () {
    final e = _engine();
    final s = _pending(_start(e, 2), BossReaction.repeat, focus: 'p1');
    s.party.first.hp = 0;
    final hit = _boss(e, s);
    expect(_damageTo(hit, 'p2'), greaterThan(0));
    expect(hit.state.enemies.first.react, 0);
  });

  test('cooldown: no answer until reactCooldown actions went by', () {
    final e = _engine();
    var s = _boss(e, _pending(_start(e, 2), BossReaction.guard)).state;
    for (var i = 1; i < t.i('reactCooldown'); i++) {
      s.party.first
        ..repeatId = 'attack'
        ..repeatCount = 99;
      s = _boss(e, s).state;
      expect(s.enemies.first.react, 0, reason: 'action $i');
    }
  });

  test('a phase change drops the pending answer', () {
    final e = _engine();
    final s = _pending(_start(e, 2), BossReaction.repeat, focus: 'p1');
    s.enemies.first.hp = (s.enemies.first.maxHp * t.d('p2Gate')).ceil() + 1;
    final after = _attack(e, s, 'p1', 1);
    expect(after.enemies.first.phase, 2);
    expect(after.enemies.first.react, 0);
    expect(after.enemies.first.reactFocus, isNull);
    expect(after.party.first.repeatCount, 0);
  });

  test('every turn mode announces and does the same answer', () {
    for (final mode in TurnRule.values) {
      final e = _engine();
      final s = _pending(
          _start(e, 2, rule: mode), BossReaction.repeat, focus: 'p2')
        ..groupPhase = false;
      expect(AbyssRules.nextMove(d, s.enemies.first).labelKey, endsWith('rebote_gel'));
      final hit = _boss(e, s);
      expect(_damageTo(hit, 'p2'), greaterThan(0), reason: mode.name);
      expect(_damageTo(hit, 'p1'), 0, reason: mode.name);
    }
  });

  test('the state survives copy and JSON, so guests see the same', () {
    final e = _engine();
    final s = _attack(e, _start(e, 2), 'p1', t.i('reactRepeat'));
    final live = _boss(e, s).state;
    final b = live.enemies.first
      ..reactLast = 'p2'
      ..reactCooldown = 2
      ..reactGuards = 1
      ..reactHealed = 7;
    final json = jsonDecode(jsonEncode(_json.combatantToJson(b)));
    final back = _json.combatantFromJson(asJson(json));
    expect(_json.combatantToJson(back), _json.combatantToJson(b));
    expect(_json.combatantToJson(b.copy()), _json.combatantToJson(b));
    expect(back.reactFocus, 'p1');
    expect(AbyssRules.nextMove(d, back).labelKey, endsWith('rebote_gel'));
    final p = live.party.first;
    expect(_json.combatantToJson(_json.combatantFromJson(_json.combatantToJson(p))),
        _json.combatantToJson(p));
  });

  test('a plain Rey Limo (Travesía) keeps no counts and never answers', () {
    final e = _engine();
    var s = _attack(e, _start(e, 2, phased: false), 'p1', 6);
    expect(s.party.first.repeatId, isNull);
    for (var i = 0; i < 6; i++) {
      s = _boss(e, s, guarding: {'p1', 'p2'}).state;
      final j = _json.combatantToJson(s.enemies.first);
      expect(j.keys.where((k) => k.startsWith('rx')), isEmpty);
    }
  });
}
