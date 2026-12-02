// Duels between two player kits (docs/specs/tournament.md § 5 and § 12).
import 'dart:convert';

import 'package:echos_del_tiempo/game_engine/data/ascension_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/game_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/passive_tree_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/skills_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/tuning_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/ascension.dart';
import 'package:echos_del_tiempo/game_engine/models/attributes.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_command.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_event.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_state.dart';
import 'package:echos_del_tiempo/game_engine/models/duel.dart';
import 'package:echos_del_tiempo/game_engine/models/passive_mechanic.dart';
import 'package:echos_del_tiempo/game_engine/models/passive_tree.dart';
import 'package:echos_del_tiempo/game_engine/models/player_state.dart';
import 'package:echos_del_tiempo/game_engine/models/skill.dart';
import 'package:echos_del_tiempo/game_engine/models/status.dart';
import 'package:echos_del_tiempo/game_engine/rules/battle_engine.dart';
import 'package:echos_del_tiempo/game_engine/rules/duel_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/mulberry32.dart';
import 'package:echos_del_tiempo/game_engine/serialization/session_json.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

const _catalog = GameCatalog.standard;
const _sj = SessionJson();

T _pick<T>(double Function() r, List<T> l) => l[(r() * l.length).floor()];

BattlePartyMember _fighter(String id, String classId,
    {int seed = 1, int level = 30, List<String> skills = const []}) {
  final r = mulberry32(seed);
  final all = [
    for (final a in kAscensions.values)
      if (a.classId == classId) a
  ];
  final asc = all.isEmpty ? null : _pick(r, all);
  return BattlePartyMember(
    id: id,
    name: id,
    build: PlayerBuild(
      classId: classId,
      level: level,
      attributes:
          PlayerAttributes.base(_catalog.classes[classId]!.baseAttributes),
      equippedWeapon:
          _catalog.weapons.values.firstWhere((w) => w.classId == classId),
      passiveProgress: PlayerPassiveProgress([
        for (final n in kPassiveTree.nodes.values)
          if (n.kind != 'st' && r() < 0.4) n.id
      ]),
      ascension: asc == null
          ? AscensionProgress.empty
          : AscensionProgress(
              id: asc.id, nodes: [for (final n in asc.nodes) n.id]),
    ),
    ult: 100,
    potions: 5,
    extraSkills: skills,
  );
}

BattleCommand _command(double Function() r, BattleState s, Combatant p) {
  final foe = s.foesOf(p).first.id;
  final target = r() < 0.8 ? foe : p.id;
  final x = r();
  if (x < 0.65 && p.skillIds.isNotEmpty) {
    return SkillCommand(_pick(r, p.skillIds), targetId: target);
  }
  if (x < 0.8) return UltimateCommand(targetId: target);
  if (x < 0.86) return const DefendCommand();
  if (x < 0.88) return const WaitCommand();
  return AttackCommand(targetId: foe);
}

/// What both fighters and their summons look like, whatever their side.
String _view(BattleState s) => jsonEncode([
      for (final id in ['f0', 'f1'])
        if (s.byId(id) case final c?)
          [id, c.hp, c.mp, c.ult, c.breakGauge, c.nextTurn, '${c.statuses}'],
      [for (final c in s.summons) '${c.summonOwner}:${c.hp}'],
      s.currentId,
      s.duel!.winner,
      s.duel!.end?.name,
    ]);

typedef _Result = ({BattleState last, List<String> steps, Set<String> used});

/// Plays a whole duel with random commands; [saved] reloads it each step
/// and [force] is tried first in every turn.
_Result _duel(BattlePartyMember a, BattlePartyMember b, int seed,
    {bool saved = false, String? force}) {
  // The choices never share dice with the engine.
  final r = mulberry32(seed * 31 + 7);
  final engine =
      BattleEngine(stats: statsCalc, random: mulberry32(seed * 17 + 3));
  var s = engine.startDuel(a: a, b: b, seed: seed).state;
  final steps = [_view(s)];
  final used = <String>{};
  for (var i = 0; i < 1500 && !s.ended; i++) {
    BattleStep? next;
    final cur = s.current;
    if (cur != null && cur.alive && cur.isPlayer) {
      for (var k = 0; k < 12 && next == null; k++) {
        final cmd = force != null && k == 0
            ? SkillCommand(force, targetId: s.foesOf(cur).first.id)
            : _command(r, s, cur);
        next = engine.command(s, cur.id, cmd);
        if (next != null && cmd is SkillCommand) {
          used.add('${cur.id}:${cmd.skillId}');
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
    if (saved) {
      s = _sj.battleStateFromJson(
          jsonDecode(jsonEncode(_sj.battleStateToJson(s)))
              as Map<String, dynamic>);
    }
    steps.add(_view(s));
  }
  return (last: s, steps: steps, used: used);
}

void _same(_Result x, _Result y, String why) {
  for (var i = 0; i < x.steps.length && i < y.steps.length; i++) {
    expect(y.steps[i], x.steps[i], reason: '$why, step $i');
  }
  expect(y.steps.length, x.steps.length, reason: why);
}

/// Runs every case and reports all the ones that fail together.
void _each(Map<String, void Function()> cases) {
  final failed = <String>[];
  for (final MapEntry(:key, :value) in cases.entries) {
    try {
      value();
      // ignore: avoid_catches_without_on_clauses
    } catch (e) {
      failed.add('$key: ${'$e'.split('\n').take(6).join(' | ')}');
    }
  }
  expect(failed, isEmpty,
      reason: '${failed.length}/${cases.length}\n${failed.take(12).join('\n')}');
}

void main() {
  final classes = _catalog.classes.keys.toList();
  final skills = _catalog.skills.keys.toList();

  test('every class pair ends, with a winner and a reason', () {
    final ends = <DuelEnd>{};
    _each({
      for (final (i, ca) in classes.indexed)
        for (final (j, cb) in classes.indexed)
          for (var n = 0; n < 2; n++)
            '$ca-$cb $n': () {
              final seed = i * 100 + j * 10 + n;
              final d = _duel(_fighter('f0', ca, seed: seed),
                      _fighter('f1', cb, seed: seed + 5), seed)
                  .last;
              expect(d.ended, isTrue);
              expect(['f0', 'f1'], contains(d.duel!.winner));
              expect(d.outcome!.victory, d.duel!.winner == 'f0');
              expect((d.outcome!.xp, d.outcome!.credits), (0, 0));
              ends.add(d.duel!.end!);
            },
    });
    expect(ends, contains(DuelEnd.ko));
  });

  test('swapping sides gives exactly the same fight', () {
    _each({
      for (final (i, ca) in classes.indexed)
        for (final (j, cb) in classes.indexed)
          '$ca-$cb': () {
            final seed = 4000 + i * 100 + j;
            final a = _fighter('f0', ca, seed: seed);
            final b = _fighter('f1', cb, seed: seed + 5);
            _same(_duel(a, b, seed), _duel(b, a, seed), 'swap');
          },
    });
  });

  /// One [skill] from f0, ready for it, against a hurt f1.
  (BattleState, BattleState?) cast(String skill, int i, {required bool swap}) {
    final engine =
        BattleEngine(stats: statsCalc, random: mulberry32(500 + i));
    final a = _fighter('f0', classes[i % classes.length],
        seed: 9000 + i, skills: [skill]);
    final b = _fighter('f1', classes[(i + 3) % classes.length],
        seed: 9005 + i, skills: [skill]);
    final s = engine
        .startDuel(a: swap ? b : a, b: swap ? a : b, seed: i)
        .state;
    s.byId('f0')!
      ..speed = 999
      ..hp = s.byId('f0')!.maxHp ~/ 2;
    s.byId('f1')!.hp = s.byId('f1')!.maxHp ~/ 2;
    final ready = engine.nextTurn(s).state;
    expect(ready.currentId, 'f0');
    final me = ready.byId('f0')!;
    me
      ..mp = 99
      ..pulse = BattleEngine.pulseMax;
    final foe = ready.byId('f1')!;
    for (final k in [StatusKind.burn, StatusKind.poison]) {
      foe.statuses[k] = 5;
    }
    return (
      ready,
      engine
          .command(ready, 'f0', SkillCommand(skill, targetId: 'f1'))
          ?.state
    );
  }

  test('every skill does the same from both sides and never mixes them up',
      () {
    final refused = <String>[];
    _each({
      for (final (i, skill) in skills.indexed)
        skill: () {
          final (before, x) = cast(skill, i, swap: false);
          final (_, y) = cast(skill, i, swap: true);
          expect(x == null, y == null);
          if (x == null) return refused.add(skill);
          expect(_view(y!), _view(x));
          // It never heals the rival.
          expect(x.byId('f1')!.hp,
              lessThanOrEqualTo(before.byId('f1')!.hp));
          final kind = _catalog.skills[skill]!.kind;
          if (kind == SkillKind.heal) {
            expect(x.byId('f0')!.hp,
                greaterThanOrEqualTo(before.byId('f0')!.hp));
          }
        },
    });
    // Quebrar asks for a Fissured target and haste has nobody to haste.
    expect(
        refused.where((s) =>
            !kBaseQuebrarIds.contains(s) &&
            _catalog.skills[s]!.kind != SkillKind.haste),
        isEmpty);
  });

  test('every ultimate does the same from both sides', () {
    final cast_ = <String>{};
    BattleState? cast(String ult, String classId, int i, {required bool swap}) {
      final engine =
          BattleEngine(stats: statsCalc, random: mulberry32(700 + i));
      final base = _fighter('f0', classId, seed: i);
      final b0 = base.build;
      final a = BattlePartyMember(
        id: 'f0',
        name: 'f0',
        build: PlayerBuild(
          classId: classId,
          level: 30,
          attributes: b0.attributes,
          equippedWeapon: b0.equippedWeapon,
          passiveProgress: b0.passiveProgress,
          ascension: b0.ascension,
          ultSel: ult,
        ),
      );
      final b = _fighter('f1', classes[(i + 1) % classes.length], seed: i + 5);
      final s =
          engine.startDuel(a: swap ? b : a, b: swap ? a : b, seed: i).state;
      s.byId('f0')!.speed = 999;
      final ready = engine.nextTurn(s).state;
      ready.byId('f0')!.ult = 100;
      final out = engine
          .command(ready, 'f0', const UltimateCommand(targetId: 'f1'))
          ?.state;
      if (out != null) {
        // A choice that isn't valid falls back to the class one.
        cast_.add(ultimateOf(ready.byId('f0')!)!.id);
        expect(out.byId('f1')!.hp,
            lessThanOrEqualTo(ready.byId('f1')!.hp));
      }
      return out;
    }

    _each({
      for (final (i, ult) in _catalog.playerUlts.keys.indexed)
        for (final c in classes)
          '$ult $c': () {
            final x = cast(ult, c, i, swap: false);
            final y = cast(ult, c, i, swap: true);
            expect(x == null, y == null);
            if (x == null) return;
            expect(_view(y!), _view(x));
          },
    });
    expect(cast_, containsAll(_catalog.playerUlts.keys));
  });

  test('whole duels around each skill are the same from both sides', () {
    _each({
      for (final (i, skill) in skills.indexed)
        skill: () {
          final seed = 9000 + i;
          final a = _fighter('f0', classes[i % classes.length],
              seed: seed, skills: [skill]);
          final b = _fighter('f1', classes[(i + 3) % classes.length],
              seed: seed + 5, skills: [skill]);
          _same(_duel(a, b, seed, force: skill),
              _duel(b, a, seed, force: skill), 'swap');
        },
    });
  });

  test('saving and loading at every step changes nothing', () {
    _each({
      for (final (i, c) in classes.indexed)
        c: () {
          final a = _fighter('f0', c, seed: i);
          final b =
              _fighter('f1', classes[(i + 1) % classes.length], seed: i + 9);
          _same(_duel(a, b, i), _duel(a, b, i, saved: true), 'saved');
        },
    });
  });

  group('endings', () {
    late BattleEngine engine;
    BattleState start({int seed = 2}) => engine
        .startDuel(
            a: _fighter('f0', classes.first),
            b: _fighter('f1', classes.first),
            seed: seed)
        .state;
    setUp(() => engine = BattleEngine(stats: statsCalc, random: () => 0.5));

    BattleState turnOf(BattleState s, String id) {
      final ready = s.copy();
      ready.byId(id)!.speed = 999;
      final out = engine.nextTurn(ready).state;
      expect(out.currentId, id);
      return out;
    }

    test('giving up or not coming back, from both sides, only once', () {
      for (final (id, other) in [('f0', 'f1'), ('f1', 'f0')]) {
        for (final end in [DuelEnd.surrender, DuelEnd.forfeit]) {
          final s = engine.concedeDuel(start(), id, end: end)!.state;
          expect((s.duel!.winner, s.duel!.end), (other, end));
          expect(engine.concedeDuel(s, other), isNull);
        }
      }
      expect(engine.concedeDuel(start(), 'nobody'), isNull);
    });

    test('idle turns lose; playing one starts over', () {
      for (final (id, other) in [('f0', 'f1'), ('f1', 'f0')]) {
        var s = turnOf(start(), id);
        s.duel!.fighters[id]!.idle = DuelRules.maxTimeouts - 1;
        final played = engine.command(s, id, const DefendCommand())!.state;
        expect(played.duel!.fighters[id]!.idle, 0);
        s = engine.timeout(s)!.state;
        expect((s.duel!.winner, s.duel!.end), (other, DuelEnd.idle));
      }
    });

    test('limit: HP share, then real damage, then the seed', () {
      BattleState limit(void Function(BattleState) f, {int seed = 2}) {
        final s = turnOf(start(seed: seed), 'f0');
        for (final x in s.duel!.fighters.values) {
          x.turns = DuelRules.maxTurns;
        }
        // Full HP, so nothing heals between here and the count.
        for (final c in [...s.party, ...s.enemies]) {
          c.hp = c.maxHp ~/ 2;
        }
        f(s);
        return engine.command(s, 'f0', const PassCommand())!.state;
      }

      var s = limit((s) => s.byId('f0')!.hp -= 50);
      expect((s.duel!.winner, s.duel!.end), ('f1', DuelEnd.limit));
      s = limit((s) => s.duel!.fighters['f1']!.dealt = 9);
      expect(s.duel!.winner, 'f1');
      expect({
        for (final seed in [2, 3]) limit((_) {}, seed: seed).duel!.winner
      }, {
        'f0',
        'f1'
      });
    });

    test('both down in one action: real damage, then the seed', () {
      for (final winner in ['f0', 'f1']) {
        final s = start();
        s.byId('f1')!.hp = 0;
        s.byId('f0')!
          ..hp = 1
          ..statuses[StatusKind.poison] = 5;
        s.duel!.fighters[winner]!.dealt = 999;
        final end = engine.nextTurn(s).state;
        expect((end.duel!.winner, end.duel!.end), (winner, DuelEnd.doubleKo));
      }
    });

    test('no items, dual skills, helpers, exits or rival turns', () {
      final s = turnOf(start(), 'f0');
      for (final id in ['f1', 'nobody']) {
        expect(engine.command(s, id, const DefendCommand()), isNull);
      }
      for (final cmd in const <BattleCommand>[
        ItemCommand(BattleItem.potion),
        DualCommand('f1'),
      ]) {
        expect(engine.command(s, 'f0', cmd), isNull);
      }
      final joined = engine.join(s, _fighter('x', classes.last)).state;
      expect((joined.party.length, joined.enemies.length), (1, 1));
      expect(engine.leave(s, 'f0').state.byId('f0'), isNotNull);
    });
  });

  group('by rounds', () {
    final engine = BattleEngine(stats: statsCalc, random: () => 0.5);
    BattleState start({double fast = 12, int seed = 2}) {
      final s = engine
          .startDuel(
              a: _fighter('f0', 'guerrero'),
              b: _fighter('f1', 'guerrero'),
              seed: seed)
          .state;
      expect(s.turnRule, TurnRule.porRonda);
      s.byId('f0')!.speed = fast;
      s.byId('f1')!.speed = 10;
      return s;
    }

    BattleState play(BattleState s, String id, BattleCommand c) =>
        engine.command(s, id, c)!.state;

    test('once per round each, however fast; the faster one first', () {
      for (final fast in [100.0, 1.0]) {
        final order = fast > 10 ? const ['f0', 'f1'] : const ['f1', 'f0'];
        var s = start(fast: fast);
        for (var round = 1; round <= 5; round++) {
          for (final id in order) {
            s = engine.nextTurn(s).state;
            expect((s.round, s.currentId, s.awaitingGroup), (round, id, false));
            s = play(s, id, const PassCommand());
          }
        }
        expect({for (final f in s.duel!.fighters.values) f.turns}, {5});
      }
    });

    test('a speed tie is decided by the seed, not by the side', () {
      for (final seed in [2, 3]) {
        final s = engine.nextTurn(start(fast: 10, seed: seed)).state;
        expect(s.currentId, s.duel!.first);
      }
    });

    test('WAIT goes after the rival, once, without starting again', () {
      var s = engine.nextTurn(start()).state;
      final pulse = s.byId('f0')!.pulse;
      expect(engine.command(s, 'f1', const WaitCommand()), isNull);
      s = play(s, 'f0', const WaitCommand());
      s = engine.nextTurn(s).state;
      expect(s.currentId, 'f1');
      expect(engine.command(s, 'f1', const WaitCommand()), isNotNull);
      expect(engine.command(s, 'f0', const WaitCommand()), isNull);
      s = play(s, 'f1', const PassCommand());
      s = engine.nextTurn(s).state;
      expect((s.currentId, s.round, s.byId('f0')!.pulse), ('f0', 1, pulse));
      expect(engine.command(s, 'f0', const WaitCommand()), isNull);
      s = play(s, 'f0', const PassCommand());
      expect(engine.nextTurn(s).state.round, 2);
    });

    test('an extra action is in the same turn, once', () {
      var s = engine.nextTurn(start()).state;
      s.byId('f0')!.extraTurn = 1;
      s = engine.timeout(s)!.state;
      s = engine.nextTurn(s).state;
      expect((s.currentId, s.round), ('f0', 1));
      s = play(s, 'f0', const PassCommand());
      s = engine.nextTurn(s).state;
      expect((s.currentId, s.duel!.fighters['f0']!.turns), ('f1', 1));
      s = play(s, 'f1', const EndTurnCommand());
      s = engine.nextTurn(s).state;
      expect((s.currentId, s.round), ('f0', 2));
    });
  });

  test('stats stay near the reference at any level; HP full and no ULT', () {
    final engine = BattleEngine(stats: statsCalc, random: () => 0.5);
    for (final c in classes) {
      for (final level in [1, 30, 60]) {
        final f = _fighter('f0', c, seed: level, level: level);
        final me = engine
            .startDuel(a: f, b: _fighter('f1', c), seed: 1)
            .state
            .byId('f0')!;
        final ref = statsCalc.calculate(
            DuelRules.reference(DuelRules.build(f.build), statsCalc, _catalog));
        expect(me.maxHp / ref.maxHp,
            closeTo(tuning(TuningId.duel).d('hp.$c'), 0.01),
            reason: '$c $level');
        expect((me.hp, me.ult), (me.maxHp, 0));
      }
    }
  });

  test('reflected damage is reduced for the duel only once', () {
    final engine = BattleEngine(stats: statsCalc, random: () => 0.5);
    for (final id in ['f0', 'f1']) {
      final foe = id == 'f0' ? 'f1' : 'f0';
      BattlePartyMember plain(String id) {
        final m = _fighter(id, 'guerrero');
        return BattlePartyMember(
          id: id,
          name: id,
          build: PlayerBuild(
            classId: 'guerrero',
            level: 30,
            attributes: m.build.attributes,
            equippedWeapon: m.build.equippedWeapon,
          ),
        );
      }

      final s = engine
          .startDuel(a: plain('f0'), b: plain('f1'), seed: 2)
          .state
        ..currentId = id;
      s.byId(foe)!.effects = [
        TimedEffect(
            sourceId: 'egidaEspinosa',
            stat: BuffStat.shield,
            value: 9999,
            turns: 2,
            ownerId: foe),
      ];
      final out = engine.command(s, id, AttackCommand(targetId: foe))!;
      final absorbed = out.events
          .whereType<ShieldEvent>()
          .firstWhere((e) => e.targetId == foe && e.absorbed)
          .amount;
      final back = out.events
          .whereType<DamageEvent>()
          .firstWhere((e) => e.targetId == id)
          .amount;
      expect(absorbed, greaterThan(5));
      expect(back,
          (absorbed * _catalog.skills['egidaEspinosa']!.shieldReflect).round());
    }
  });

  test('fighters are never Fissured and summons are never a target', () {
    _each({
      for (final (i, c) in classes.indexed)
        c: () {
          final engine =
              BattleEngine(stats: statsCalc, random: mulberry32(40 + i));
          final r = mulberry32(80 + i);
          var s = engine
              .startDuel(
                  a: _fighter('f0', c, seed: i),
                  b: _fighter('f1', 'maga', seed: i + 3, skills: ['enjambre']),
                  seed: i)
              .state;
          for (var k = 0; k < 600 && !s.ended; k++) {
            expect(s.byId('f0')!.fissured || s.byId('f1')!.fissured, isFalse);
            final cur = s.current;
            BattleStep? next;
            if (cur != null && cur.isPlayer && cur.alive) {
              for (final x in s.summons) {
                expect(s.foesOf(cur), isNot(contains(x)));
              }
              next = engine.command(s, cur.id, _command(r, s, cur)) ??
                  engine.timeout(s);
            } else if (cur != null && cur.isSummon) {
              next = engine.enemyTurn(s);
            }
            if (next == null && cur != null) s = s.copy()..currentId = null;
            s = (next ?? engine.nextTurn(s)).state;
          }
        },
    });
  });

  group('rising damage', () {
    final base = tuning(TuningId.duel);
    void use(Map<String, num> v) =>
        kTuning[TuningId.duel] = TuningDef(base.name, {...base.values, ...v});
    tearDown(() => kTuning[TuningId.duel] = base);

    test('starts at round 12 with +30%, and 0 turns it off', () {
      expect(DuelRules.rise(1), 1);
      expect(DuelRules.rise(11), 1);
      expect(DuelRules.rise(12), closeTo(1.3, 1e-9));
      expect(DuelRules.rise(13), closeTo(1.6, 1e-9));
      use({'riseFrom': 0});
      for (final round in [1, 12, 40]) {
        expect(DuelRules.rise(round), 1);
      }
    });

    test('rises each round from riseFrom on; healing stays the same', () {
      final heal = DuelRules.heal(1000);
      use({'riseFrom': 8, 'risePer': 0.25, 'dmgMult': 0.5});
      expect([for (final r in [1, 7, 8, 9, 12]) DuelRules.rise(r)],
          [1, 1, 1.25, 1.5, 2.25]);
      expect(DuelRules.damage(100, 7), 50);
      expect(DuelRules.damage(100, 9), 75);
      expect(DuelRules.damage(0, 9), 0);
      expect(DuelRules.heal(1000), heal);
    });

    test('hits and statuses in a fight use its round, for both', () {
      use({'riseFrom': 8, 'risePer': 1.0});
      final engine = BattleEngine(stats: statsCalc, random: () => 0.5);
      for (final id in ['f0', 'f1']) {
        final foe = id == 'f0' ? 'f1' : 'f0';
        int hit(int round) {
          final s = engine
              .startDuel(
                  a: _fighter('f0', 'guerrero'),
                  b: _fighter('f1', 'guerrero'),
                  seed: 2)
              .state
            ..round = round
            ..currentId = id;
          final out = engine.command(s, id, AttackCommand(targetId: foe))!;
          return s.byId(foe)!.hp - out.state.byId(foe)!.hp;
        }

        int poison(int round) {
          final s = engine
              .startDuel(
                  a: _fighter('f0', 'guerrero'),
                  b: _fighter('f1', 'guerrero'),
                  seed: 2)
              .state
            ..round = round;
          s.byId(id)!
            ..speed = 999
            ..statuses[StatusKind.poison] = 3;
          final out = engine.nextTurn(s);
          return out.events
              .whereType<DamageEvent>()
              .where((e) => e.targetId == id && e.fromStatus)
              .fold(0, (a, e) => a + e.amount);
        }

        expect(hit(1), greaterThan(0));
        expect(hit(9), greaterThan(hit(1) * 2));
        expect(poison(1), greaterThan(0));
        expect(poison(9), greaterThan(poison(1) * 2));
      }
    });

    test('the first hit of the duel is weaker (firstHitMult)', () {
      use({'dmgMult': 1.0});
      expect(DuelRules.damage(100, 1, first: true), 75);
      expect(DuelRules.damage(100, 1), 100);
      use({});
      final engine = BattleEngine(stats: statsCalc, random: () => 0.5);
      final s = engine
          .startDuel(
              a: _fighter('f0', 'guerrero'),
              b: _fighter('f1', 'guerrero'),
              seed: 2)
          .state
        ..currentId = 'f0';
      final hp0 = s.byId('f1')!.hp;
      final one = engine.command(s, 'f0', const AttackCommand(targetId: 'f1'))!;
      final first = hp0 - one.state.byId('f1')!.hp;
      final again = one.state..currentId = 'f0';
      final hp1 = again.byId('f1')!.hp;
      final two =
          engine.command(again, 'f0', const AttackCommand(targetId: 'f1'))!;
      final second = hp1 - two.state.byId('f1')!.hp;
      expect(first, greaterThan(0));
      expect(first, lessThan(second));
    });

    test('is the same from both sides and after loading', () {
      use({'riseFrom': 2, 'risePer': 0.3});
      for (final c in classes) {
        final a = _fighter('f0', c), b = _fighter('f1', classes.first, seed: 2);
        final steps = _duel(a, b, 5).steps;
        expect(_duel(b, a, 5).steps, steps, reason: c);
        expect(_duel(a, b, 5, saved: true).steps, steps, reason: c);
      }
    });
  });

  test('signing up needs level 30 and an ascension of the class', () {
    for (final a in kAscensions.values) {
      bool can(int level, String? id, [String? classId]) => DuelRules.canEnter(
          classId: classId ?? a.classId,
          level: level,
          ascension: AscensionProgress(id: id));
      expect(can(30, a.id), isTrue);
      expect(can(50, a.id), isTrue);
      expect(can(29, a.id), isFalse);
      expect(can(30, null), isFalse);
      expect(can(30, 'nothing'), isFalse);
      expect(can(30, a.id, classes.firstWhere((c) => c != a.classId)), isFalse);
    }
  });

  test('class settings even out speed, HP, power and the nodes that count',
      () {
    final base = tuning(TuningId.duel);
    addTearDown(() => kTuning[TuningId.duel] = base);
    Combatant of(String c, [Map<String, num> values = const {}]) {
      kTuning[TuningId.duel] =
          TuningDef(base.name, {...base.values, ...values});
      final plain = _fighter('f0', c).build;
      final f = BattlePartyMember(
          id: 'f0',
          name: 'f0',
          build: PlayerBuild(
              classId: c,
              level: 30,
              attributes: plain.attributes,
              equippedWeapon: plain.equippedWeapon));
      return BattleEngine(stats: statsCalc, random: () => 0.5)
          .startDuel(a: f, b: _fighter('f1', c), seed: 1)
          .state
          .byId('f0')!;
    }

    for (final c in classes) {
      final a = of(c, {'hp.$c': 1.0, 'power.$c': 1.0});
      final b = of(c, {'hp.$c': 2.0, 'power.$c': 2.0});
      expect(b.maxHp, closeTo(a.maxHp * 2, 1));
      expect(b.attack, closeTo(a.attack * 2, 1));
      expect(b.speed, a.speed);
      final s = of(c, {'speedMix': 1.0, 'statMin': 1.0, 'statMax': 1.0});
      expect(s.speed, closeTo(10, 0.001));
    }
    final build = _fighter('f0', classes.first).build;
    kTuning[TuningId.duel] = TuningDef(
        base.name, {...base.values, 'maxPassives': 5, 'maxAscension': 2});
    final cut = DuelRules.build(build);
    expect(cut.passiveProgress.takenNodeIds,
        build.passiveProgress.takenNodeIds.take(5));
    expect(cut.ascension.nodes, build.ascension.nodes.take(2));
    expect(cut.ascension.id, build.ascension.id);
  });

  test('a duel never touches the fighter it was made from', () {
    final f = _fighter('f0', classes.first, level: 12);
    final attributes = f.build.attributes;
    final weapon = f.build.equippedWeapon;
    final passives = [...f.build.passiveProgress.takenNodeIds];
    _duel(f, _fighter('f1', classes.last), 5);
    expect((f.build.level, f.potions, f.ult), (12, 5, 100));
    expect(identical(f.build.attributes, attributes), isTrue);
    expect(identical(f.build.equippedWeapon, weapon), isTrue);
    expect(f.build.passiveProgress.takenNodeIds, passives);
  });
}
