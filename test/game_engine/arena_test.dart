// The arena: control, spectators and reconnection (tournament.md § 6).
import 'dart:convert';

import 'package:echos_del_tiempo/game_engine/data/game_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_command.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_state.dart';
import 'package:echos_del_tiempo/game_engine/models/duel.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/models/session_event.dart';
import 'package:echos_del_tiempo/game_engine/rules/duel_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_engine.dart';
import 'package:echos_del_tiempo/game_engine/serialization/action_json.dart';
import 'package:echos_del_tiempo/game_engine/serialization/session_json.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

String _key(String c) => c * 32;

class _Game {
  _Game() {
    for (final (id, c) in [('h', 'a'), ('p1', 'b'), ('p2', 'c')]) {
      // Same name and class: only the key tells them apart.
      join(id, c);
    }
  }

  final we = WorldEngine(sessionEngine(freeMovement: true));
  late final w = we.create(we.engine.create());

  WorldStep? join(String id, String c) =>
      we.addPlayer(w, id, newProfile('Ana', 'guerrero'), duelKey: _key(c));

  WorldStep? start({DuelSide? b, Set<String> entrants = const {}}) =>
      we.startDuel(w,
          fight: 'x1',
          a: DuelSide.human(_key('a')),
          b: b ?? DuelSide.human(_key('b')),
          seed: 4,
          entrants: entrants);

  GameSession? get arena => w.rooms[kArenaRoom];
  SessionBattle get battle => arena!.battle!;
  DuelMatch get match => battle.duel!;

  WorldStep? send(String id, SessionAction a) => we.apply(w, id, a);

  void run(double seconds) {
    for (var t = 0.0; t < seconds - 1e-9; t += 0.25) {
      we.tick(w, 0.25);
    }
  }

  /// Until a human can play; returns who and the fighter.
  (String, String) turn() {
    for (var i = 0; i < 400; i++) {
      final cur = battle.state.current;
      if (battle.wait <= 0 &&
          cur != null &&
          match.seats[cur.id]?.playerId != null) {
        return (match.seats[cur.id]!.playerId!, cur.id);
      }
      run(0.25);
    }
    fail('no turn');
  }
}

void main() {
  test('only the fighter whose turn it is can play', () {
    final g = _Game();
    expect(g.start(), isNotNull);
    expect(g.start(), isNull);
    expect(g.match.fighterOf('h'), 'f0');
    expect(g.match.fighterOf('p1'), 'f1');
    expect(g.w.roomOf('p2'), kTownRoom);

    // The turn waits for the introduction.
    expect(g.battle.wait, DuelRules.introSec);
    expect(g.send('h', const BattleAction(AttackCommand())), isNull);
    expect(g.send('p2', const ArenaEnterAction('old')), isNull);
    expect(g.send('p2', const ArenaEnterAction('x1')), isNotNull);
    expect(g.battle.state.party, hasLength(1));
    expect(g.battle.state.enemies, hasLength(1));
    expect(g.match.fighterOf('p2'), isNull);

    final played = <String>[];
    for (var i = 0; i < 4; i++) {
      final (id, fighter) = g.turn();
      final rival = id == 'h' ? 'p1' : 'h';
      for (final other in [rival, 'p2']) {
        for (final c in const <BattleCommand>[
          AttackCommand(),
          DefendCommand(),
          PassCommand(),
          WaitCommand(),
        ]) {
          expect(g.send(other, BattleAction(c)), isNull);
        }
      }
      expect(g.send('p2', const DuelSurrenderAction('x1')), isNull);
      expect(g.send(id, const DuelSurrenderAction('old')), isNull);
      expect(g.send(id, const BattleAction(AttackCommand())), isNotNull);
      expect(g.send(id, const BattleAction(AttackCommand())), isNull);
      played.add(fighter);
    }
    expect(played.take(2).toSet(), {'f0', 'f1'});

    // A spectator leaves; a fighter doesn't.
    expect(g.send('h', const ArenaLeaveAction()), isNull);
    expect(g.send('p2', const ArenaLeaveAction()), isNotNull);
    expect(g.w.roomOf('p2'), kTownRoom);
    expect(g.match.paused, isFalse);
  });

  test('the turn limit defends, without limit it is longer', () {
    expect(DuelRules.turnSec(30), 60);
    expect(DuelRules.turnSec(null), 120);
    final g = _Game()..start();
    final (_, fighter) = g.turn();
    expect(g.arena!.turnLimit, 60);
    g.run(59);
    expect(g.battle.state.currentId, fighter);
    g.run(2);
    expect(g.battle.state.duel!.fighters[fighter]!.idle, 1);
  });

  test('giving up ends it, sends everyone back and changes nobody', () {
    final g = _Game();
    String people() => jsonEncode([
          for (final p in g.w.allPlayers.toList()
            ..sort((a, b) => a.id.compareTo(b.id)))
            [p.id, p.hp, p.mp, p.ult, p.profile.toJson()]
        ]);
    final before = people();
    g.start();
    g.send('p2', const ArenaEnterAction('x1'));
    final (id, fighter) = g.turn();
    g.send(id, const BattleAction(AttackCommand()));
    final step = g.send('p1', const DuelSurrenderAction('x1'))!;
    expect(step.eventsFor('p2').whereType<BattleStepEvent>(), isNotEmpty);
    expect(g.send('h', const DuelSurrenderAction('x1')), isNull);
    expect(g.w.duelResult, isNull);
    g.run(DuelRules.endSec + 3);
    expect(g.arena, isNull);
    expect(g.w.rooms.keys, [kTownRoom]);
    expect(g.w.town.players.keys, unorderedEquals(['h', 'p1', 'p2']));
    final r = g.w.takeDuel()!;
    expect((r.fight, r.winner, r.end), ('x1', 'f0', DuelEnd.surrender));
    expect(r.played, {_key(fighter == 'f0' ? 'a' : 'b')});
    expect(g.w.takeDuel(), isNull);
    expect(g.w.arenaKeys, isEmpty);
    expect(people(), before);
    expect(g.start(), isNotNull);
  });

  test('a fighter that drops pauses the duel and comes back to it', () {
    final g = _Game()..start();
    final (id, fighter) = g.turn();
    if (id == 'h') g.send('h', const BattleAction(PassCommand()));
    while (g.turn().$2 != 'f1') {
      g.send(g.turn().$1, const BattleAction(PassCommand()));
    }
    g.run(10);
    final left = g.battle.turnTime;
    expect(left, greaterThan(9));
    String fight() =>
        jsonEncode(const SessionJson().battleStateToJson(g.battle.state));
    final before = fight();
    g.we.removePlayer(g.w, 'p1');
    expect(g.match.paused, isTrue);
    expect(fighter, isNotEmpty);
    g.run(20);
    expect(g.match.seats['f1']!.away, closeTo(40, 0.3));
    expect(g.send('h', const BattleAction(AttackCommand())), isNull);
    expect((fight(), g.battle.turnTime), (before, left));

    // Someone with the same name and class is not that fighter.
    g.join('p3', 'd');
    expect(g.w.roomOf('p3'), kTownRoom);
    g.send('p3', const ArenaEnterAction('x1'));
    expect(g.match.paused, isTrue);

    g.join('p4', 'b');
    expect(g.w.roomOf('p4'), kArenaRoom);
    expect(g.match.fighterOf('p4'), 'f1');
    expect((g.match.paused, fight(), g.battle.turnTime), (false, before, left));
    expect(g.send('p4', const BattleAction(AttackCommand())), isNotNull);

    // A second connection with the same key never takes the seat.
    g.join('p5', 'b');
    expect(g.w.roomOf('p5'), kTownRoom);
    expect(g.match.fighterOf('p5'), isNull);
    expect(g.match.fighterOf('p4'), 'f1');

    // Dropping again doesn't give more time.
    g.we.removePlayer(g.w, 'p5');
    g.we.removePlayer(g.w, 'p4');
    g.run(39);
    expect(g.battle.state.ended, isFalse);
    g.run(2);
    expect(g.battle.state.duel!.winner, 'f0');
    expect(g.battle.state.duel!.end, DuelEnd.forfeit);
  });

  test('a fighter can give up while the rival is away', () {
    final g = _Game()..start();
    g.we.removePlayer(g.w, 'p1');
    expect(g.send('h', const DuelSurrenderAction('x1')), isNotNull);
    expect(g.battle.state.duel!.winner, 'f1');
  });

  test('both away: the time only runs with somebody signed up there', () {
    for (final signed in [true, false]) {
      final g = _Game()..start(entrants: {if (signed) _key('c')});
      g.send('p2', const ArenaEnterAction('x1'));
      g.we.removePlayer(g.w, 'p1');
      g.run(10);
      g.we.removePlayer(g.w, 'h');
      expect(g.match.clockOn, signed);
      g.run(51);
      if (signed) {
        // f1 ran out first.
        expect(g.battle.state.duel!.winner, 'f0');
        expect(g.battle.state.duel!.end, DuelEnd.forfeit);
      } else {
        expect(g.match.seats['f0']!.away, DuelRules.reconnectSec);
        expect(g.battle.state.ended, isFalse);
      }
    }
  });

  test('both out of time at once: the tiebreak decides', () {
    final g = _Game()..start(entrants: {_key('c')});
    g.send('p2', const ArenaEnterAction('x1'));
    g.battle.state.byId('f0')!.hp ~/= 2;
    g.we.removePlayer(g.w, 'p1');
    g.we.removePlayer(g.w, 'h');
    g.run(61);
    expect(g.battle.state.duel!.winner, 'f1');
    expect(g.battle.state.duel!.end, DuelEnd.forfeit);
  });

  test('an empty arena closes without a result and can start again', () {
    final g = _Game()..start();
    g.we.removePlayer(g.w, 'p1');
    g.we.removePlayer(g.w, 'h');
    expect(g.arena, isNull);
    expect(g.w.duelResult, isNull);
    g.join('p6', 'a');
    g.join('p7', 'b');
    expect(g.w.roomOf('p6'), kTownRoom);
    expect(g.start(), isNotNull);
    expect(g.match.seats['f0']!.away, DuelRules.reconnectSec);
  });

  test('against an NPC: it plays by itself until the end', () {
    final g = _Game();
    final npc = DuelSide.npc(BattlePartyMember(
        id: 'npc',
        name: 'Rival',
        build: progression.buildOf(newProfile('Rival', 'tirador'))));
    expect(g.start(b: npc), isNotNull);
    expect(g.match.seats['f1']!.npc, isTrue);
    for (var i = 0; i < 80 && !(g.arena?.battle?.state.ended ?? true); i++) {
      final cur = g.battle.state.current;
      if (cur?.id == 'f0' && g.battle.wait <= 0) {
        g.send('h', const BattleAction(PassCommand()));
      }
      g.run(1);
    }
    g.run(DuelRules.endSec + 4);
    final r = g.w.takeDuel()!;
    expect(r.winner, 'f1');
    expect(r.played, {_key('a')});
  });

  test('a duel only starts with free and different people', () {
    final g = _Game();
    expect(g.start(b: DuelSide.human(_key('a'))), isNull);
    expect(g.start(b: DuelSide.human(_key('f'))), isNull);
    expect(g.send('p1', const ProposeMissionAction('m1')), isNotNull);
    expect(g.start(), isNull);
    expect(g.w.roomOf('h'), kTownRoom);
    expect(g.arena, isNull);
  });

  test('it travels whole, without keys, and the actions too', () {
    final g = _Game()..start();
    g.we.removePlayer(g.w, 'p1');
    const codec = SessionJson(GameCatalog.standard);
    final text = jsonEncode(codec.toJson(g.arena!));
    for (final c in ['a', 'b', 'c']) {
      expect(text, isNot(contains(_key(c))));
    }
    final back = codec.fromJson(jsonDecode(text) as Map<String, Object?>);
    expect(jsonEncode(codec.toJson(back)), text);
    expect(back.battle!.duel!.paused, isTrue);
    for (final SessionAction a in [
      const ArenaEnterAction('x1'),
      const ArenaLeaveAction(),
      const DuelSurrenderAction('x1'),
    ]) {
      final j = ActionJson.toJson(a);
      final again = ActionJson.fromJson(
          jsonDecode(jsonEncode(j)) as Map<String, Object?>);
      expect(again.runtimeType, a.runtimeType);
      expect(ActionJson.toJson(again), j);
    }
  });
}
