// Team duels: N against M (docs/specs/tournament.md § 14).
import 'package:echos_del_tiempo/game_engine/data/game_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/attributes.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_command.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_state.dart';
import 'package:echos_del_tiempo/game_engine/models/duel.dart';
import 'package:echos_del_tiempo/game_engine/models/player_state.dart';
import 'package:echos_del_tiempo/game_engine/rules/battle_engine.dart';
import 'package:echos_del_tiempo/game_engine/rules/mulberry32.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

const _catalog = GameCatalog.standard;
const _classes = ['guerrero', 'mago', 'arquero', 'clerigo'];

BattlePartyMember _fighter(String id, int n) {
  final classId = _catalog.classes.containsKey(_classes[n % 4])
      ? _classes[n % 4]
      : _catalog.classes.keys.elementAt(n % _catalog.classes.length);
  return BattlePartyMember(
    id: id,
    name: id,
    build: PlayerBuild(
      classId: classId,
      level: 30,
      attributes:
          PlayerAttributes.base(_catalog.classes[classId]!.baseAttributes),
      equippedWeapon:
          _catalog.weapons.values.firstWhere((w) => w.classId == classId),
    ),
  );
}

BattleEngine _engine(int seed) =>
    BattleEngine(stats: statsCalc, random: mulberry32(seed * 17 + 3));

BattleState _start(BattleEngine e, int na, int nb, int seed) => e
    .startDuel(
      a: _fighter('f0', 0),
      b: _fighter('g0', 1),
      withA: [for (var i = 1; i < na; i++) _fighter('f$i', i * 2)],
      withB: [for (var i = 1; i < nb; i++) _fighter('g$i', i * 2 + 1)],
      seed: seed,
    )
    .state;

/// Plays to the end: every fighter attacks a living foe.
BattleState _play(BattleEngine e, BattleState s,
    {Set<String> idle = const {}, int steps = 3000}) {
  for (var i = 0; i < steps && !s.ended; i++) {
    BattleStep? next;
    final cur = s.current;
    if (cur != null && cur.alive && cur.isPlayer && !cur.isSummon) {
      if (idle.contains(cur.id)) {
        next = e.timeout(s);
      } else {
        final foe = s.foesOf(cur).firstWhere((c) => c.alive);
        next = e.command(s, cur.id, AttackCommand(targetId: foe.id)) ??
            e.timeout(s);
      }
    } else if (cur != null && cur.isSummon) {
      next = e.enemyTurn(s);
    }
    if (next == null) {
      if (cur != null) s = s.copy()..currentId = null;
      next = e.nextTurn(s);
    }
    s = next.state;
  }
  return s;
}

/// For the damage simulation (tournament.md § 14): rounds played, the
/// round the first fighter fell (0 = none) and how it ended.
(int, int, DuelEnd?) simulate(int na, int nb, int seed) {
  final e = _engine(seed);
  var s = _start(e, na, nb, seed);
  var first = 0;
  for (var i = 0; i < 3000 && !s.ended; i++) {
    s = _play(e, s, steps: 1);
    if (first == 0 &&
        [...s.party, ...s.enemies].any((c) => !c.isSummon && !c.alive)) {
      first = s.round;
    }
  }
  return (s.round, first, s.duel!.end);
}

bool _sideUp(BattleState s, bool a) =>
    (a ? s.party : s.enemies).any((c) => !c.isSummon && c.alive);

void main() {
  for (final (na, nb) in [(2, 2), (3, 3), (1, 2), (2, 3)]) {
    test('$na contra $nb: termina y gana un bando entero', () {
      for (var seed = 1; seed <= 6; seed++) {
        final e = _engine(seed);
        final s = _play(e, _start(e, na, nb, seed));
        expect(s.ended, isTrue, reason: 'seed $seed');
        final duel = s.duel!;
        expect(duel.fighters.length, na + nb);
        final winA = s.sideOf(s.byId(duel.winner!)!) == BattleSide.a;
        expect(s.outcome!.victory, winA);
        if (duel.end == DuelEnd.ko) {
          expect(_sideUp(s, winA), isTrue);
          expect(_sideUp(s, !winA), isFalse);
        }
      }
    });
  }

  test('cada personaje actúa en su ronda', () {
    final e = _engine(3);
    var s = _start(e, 2, 2, 3);
    final seen = <String>{};
    for (var i = 0; i < 40 && !s.ended && seen.length < 4; i++) {
      final cur = s.current;
      if (cur != null && cur.isPlayer && !cur.isSummon) seen.add(cur.id);
      final foe = cur == null ? null : s.foesOf(cur).firstWhere((c) => c.alive);
      final next = cur == null || foe == null
          ? e.nextTurn(s)
          : (e.command(s, cur.id, AttackCommand(targetId: foe.id)) ??
              e.nextTurn(s));
      s = next.state;
    }
    expect(seen, {'f0', 'f1', 'g0', 'g1'});
  });

  test('rendirse con un compañero en pie: cae solo ese personaje', () {
    final e = _engine(5);
    final s0 = _start(e, 2, 2, 5);
    final s = e.concedeDuel(s0, 'f1')!.state;
    expect(s.ended, isFalse);
    expect(s.byId('f1')!.alive, isFalse);
    expect(s.byId('f0')!.alive, isTrue);
    final end = e.concedeDuel(s, 'f0', end: DuelEnd.forfeit)!.state;
    expect(end.ended, isTrue);
    expect(end.outcome!.victory, isFalse);
    expect(end.duel!.end, DuelEnd.forfeit);
  });

  test('el que no actúa cae solo y su equipo sigue', () {
    final e = _engine(7);
    final s = _play(e, _start(e, 2, 2, 7), idle: {'f1'});
    expect(s.ended, isTrue);
    expect(s.byId('f1')!.alive, isFalse);
    expect(s.duel!.end, isNot(DuelEnd.idle));
  });
}
