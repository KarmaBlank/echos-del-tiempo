// The Coliseum tournament on the host (docs/specs/tournament.md § 2–4,
// § 8 and § 10).
import 'dart:convert';

import 'package:echos_del_tiempo/game_engine/data/ascension_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/duel_npc_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/ascension.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_command.dart';
import 'package:echos_del_tiempo/game_engine/models/duel_key.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/renown.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/models/tournament.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/bracket_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/duel_npc_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/tournament_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_engine.dart';
import 'package:echos_del_tiempo/game_engine/serialization/action_json.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/build_templates_fixture.dart';
import 'session_test_helpers.dart';

String _key(String c) => c * 32;
final _tid = 'd' * 32;

PlayerProfile _ready(PlayerProfile p) {
  final asc = kAscensions.values.firstWhere((a) => a.classId == p.classId);
  return p.copyWith(level: 30, ascension: AscensionProgress(id: asc.id));
}

class _Game {
  _Game([int players = 2]) {
    for (var i = 0; i < players; i++) {
      join(i == 0 ? 'h' : 'p$i', 'abcef'[i]);
    }
    setTown(town.copyWith(
        sky: const SkyState(day: 5, seed: 3),
        tournament: () =>
            TournamentState(id: _tid, phase: TourneyPhase.signup, openDay: 1)));
    w.rooms[kTownRoom] = w.town.copy()..ownerId = 'h';
  }

  final we = WorldEngine(sessionEngine(freeMovement: true));
  late final w = we.create(we.engine.create());

  void join(String id, String c, [PlayerProfile? p]) {
    we.addPlayer(w, id, p ?? newProfile('Ana', 'guerrero'), duelKey: _key(c));
    final s = w.town.copy();
    s.players[id]!.profile = _ready(s.players[id]!.profile);
    w.rooms[kTownRoom] = s;
  }

  TownState get town => w.town.town;
  TournamentState get t => town.tournament!;
  void setTown(TownState t) => w.rooms[kTownRoom] = w.town.copy()..town = t;
  WorldStep? send(String id, SessionAction a) => we.apply(w, id, a);
  void run(double seconds) {
    for (var k = 0.0; k < seconds - 1e-9; k += 0.25) {
      we.tick(w, 0.25);
    }
  }

  void startAll(Iterable<String> ids) {
    for (final id in ids) {
      expect(send(id, TourneySignupAction(_tid)), isNotNull);
    }
    run(0.25);
    expect(t.phase, TourneyPhase.ready);
    expect(send(ids.first, TourneyStartAction(_tid)), isNotNull);
  }

  /// Plays until the end: everyone gets ready, and gives up its duel
  /// after one action when [quit] says so.
  void play({bool Function(String player)? quit}) {
    for (var i = 0; i < 4000 && t.phase == TourneyPhase.running; i++) {
      final battle = w.rooms[kArenaRoom]?.battle;
      final duel = battle?.duel;
      if (duel == null) {
        for (final e in t.entrants) {
          if (e.playerId != null && !e.ready) {
            send(e.playerId!, TourneyReadyAction(_tid, true));
          }
        }
      } else if (battle!.wait <= 0 && battle.endTimer == null) {
        final fighter = battle.state.currentId;
        final cur = duel.seats[fighter]?.playerId;
        if (cur != null) {
          final acted = battle.state.duel!.fighters[fighter]!.actions > 0;
          send(
              cur,
              acted && (quit?.call(cur) ?? true)
                  ? DuelSurrenderAction(duel.fight)
                  : const BattleAction(AttackCommand()));
        }
      }
      run(0.5);
    }
    expect(t.phase, TourneyPhase.cooldown);
  }
}

void main() {
  setUpAll(installBuildTemplates);

  group('phases', () {
    TownState ready(int day) {
      final d = TournamentRules.def()!;
      const base = TownState();
      return base
          .withResident(base
              .resident(d.proposer)
              .copyWith(invited: true, rep: d.minRep))
          .copyWith(
              sky: SkyState(day: day, seed: 3),
              renown: RenownState(zones: {for (var z = 1; z <= 10; z++) z}));
    }

    TownState step(TownState t) => TournamentRules.step(t, DuelKey.create);

    test('requirements, sign-up days, ready and back', () {
      const empty = TownState(sky: SkyState(day: 4, seed: 3));
      expect(step(empty), same(empty));
      expect(TournamentRules.requirements(empty).map((r) => r.met),
          [false, false, false]);
      var t = ready(4);
      expect(TournamentRules.requirements(t).every((r) => r.met), isTrue);
      t = step(t);
      expect(t.tournament!.phase, TourneyPhase.signup);
      expect(t.tournament!.openDay, 6);
      t = t.copyWith(sky: const SkyState(day: 9, seed: 3));
      expect(step(t), same(t), reason: 'nobody signed up: it waits');
      final open = t.tournament!;
      t = t.copyWith(
          // Losing a requirement later changes nothing.
          renown: const RenownState(),
          tournament: () => TournamentRules.signUp(open,
              key: _key('a'), name: 'Ana', classId: 'maga'));
      t = step(t);
      expect(t.tournament!.phase, TourneyPhase.ready);
      final full = t.tournament!;
      t = step(t.copyWith(
          tournament: () => TournamentRules.leave(full, _key('a'))));
      expect(t.tournament!.phase, TourneyPhase.signup);
    });

    test('the wait starts when it ends, also when cancelled', () {
      final d = TournamentRules.def()!;
      var t = TournamentRules.cancel(step(ready(4)))!;
      expect(t.renown.tourneys, 0);
      expect(t.tourneyPrizes, isEmpty);
      expect(TournamentRules.waitDays(t), d.cooldown);
      expect(step(t), same(t));
      t = t.copyWith(sky: SkyState(day: 4 + d.cooldown, seed: 3));
      expect(TournamentRules.waitDays(t), 0);
      expect(step(t).tournament!.phase, TourneyPhase.signup);
    });

    test('an accepted tournament of the old system keeps its day', () {
      final d = TournamentRules.def()!;
      final t = step(TownState(
          sky: const SkyState(day: 8, seed: 3),
          renown: RenownState(scheduled: {d.id: 9}, tourneys: 2)));
      expect(t.tournament!.openDay, 9);
      expect(t.renown.scheduled, isEmpty);
      expect(t.renown.tourneys, 2);
    });
  });

  test('sign-up: level, ascension, one per character and the waiting list',
      () {
    final g = _Game(3);
    final low = g.w.town.copy();
    low.players['p1']!.profile = low.players['p1']!.profile.copyWith(level: 29);
    low.players['p2']!.profile = low.players['p2']!.profile
        .copyWith(ascension: AscensionProgress.empty);
    g.w.rooms[kTownRoom] = low;
    expect(g.send('p1', TourneySignupAction(_tid)), isNull);
    expect(g.send('p2', TourneySignupAction(_tid)), isNull);
    expect(g.send('h', TourneySignupAction('e' * 32)), isNull);
    expect(g.send('h', TourneySignupAction(_tid)), isNotNull);
    expect(g.send('h', TourneySignupAction(_tid)), isNull);
    // A second connection with the same key can't use it.
    g.join('p3', 'a');
    expect(g.send('p3', TourneySignupAction(_tid)), isNull);
    expect(g.send('p3', TourneyLeaveAction(_tid)), isNull);
    expect(g.send('p1', TourneyCancelAction(_tid)), isNull);

    var s = TournamentState(id: _tid, phase: TourneyPhase.ready);
    for (var i = 0; i < 9; i++) {
      s = TournamentRules.signUp(s,
          key: i.toRadixString(16) * 32, name: 'Ana', classId: 'maga')!;
    }
    final full = TournamentRules.start(s, 5)!;
    expect(full.entrants.map((e) => e.id), isNot(contains('h9')));
    expect(full.bracket!.places.toSet(), {for (var i = 1; i < 9; i++) 'h$i'});
    final moved =
        TournamentRules.start(TournamentRules.leave(s, '0' * 32)!, 5)!;
    expect(moved.bracket!.places, contains('h9'));
    expect(
        TournamentRules.signUp(full,
            key: _key('f'), name: 'Ana', classId: 'maga'),
        isNull);
  });

  test('a whole tournament: fights, renown and prizes paid once', () {
    final g = _Game(3);
    final gold = {for (final p in g.w.allPlayers) p.id: p.profile.credits};
    g.startAll(['h', 'p1', 'p2']);
    g.play(quit: (id) => id != 'h');
    expect(g.t.bracket!.winners, hasLength(Bracket.fights));
    expect(g.w.rooms.containsKey(kArenaRoom), isFalse);
    expect(g.town.renown.tourneys, 1);
    expect(TournamentRules.waitDays(g.town), TournamentRules.def()!.cooldown);
    g.run(1);
    final champion = g.t.bracket!.champion;
    for (final e in g.t.entrants) {
      final p = g.w.town.players[e.playerId]!;
      final want = TournamentRules.gold(e, champion: e.id == champion);
      expect(e.fought, isTrue);
      expect(want, greaterThanOrEqualTo(TournamentRules.goldEntry));
      expect(p.profile.credits - gold[p.id]!, want);
      expect(p.profile.champion, e.id == champion);
    }

    // It came back without the prize saved: paid on that profile.
    final before = newProfile('Ana', 'guerrero');
    g.we.removePlayer(g.w, 'p2');
    g.join('p9', 'c', before);
    g.run(1);
    final prize = g.town.tourneyPrizes.firstWhere((p) => p.playerId == 'p9');
    expect(g.w.town.players['p9']!.profile.credits,
        before.credits + prize.gold);

    // Confirmed: it isn't pending anymore and is never paid again.
    expect(g.send('p1', TourneyPrizeAckAction('e' * 32)), isNull);
    for (final id in ['h', 'p1', 'p9']) {
      expect(g.send(id, TourneyPrizeAckAction(_tid)), isNotNull);
      expect(g.send(id, TourneyPrizeAckAction(_tid)), isNull);
    }
    expect(g.town.tourneyPrizes, isEmpty);
    final now = g.w.town.players['h']!.profile;
    g.run(2);
    expect(g.w.town.players['h']!.profile.credits, now.credits);
    expect(
        PlayerProfile.fromJson(
                (jsonDecode(jsonEncode(now.toJson())) as Map).cast())
            .tourneyPrizes,
        now.tourneyPrizes);
  });

  test('the call only runs while somebody else waits; then an NPC plays', () {
    final g = _Game(2);
    g.startAll(['h', 'p1']);
    // Until a fight with a person.
    for (var i = 0; i < 60 && g.t.callLeft == null; i++) {
      g.run(0.5);
    }
    final b = g.t.bracket!;
    final (x, y) = b.pair(b.current!)!;
    final called = g.t.entrants.firstWhere((e) => e.id == x || e.id == y);
    final other = g.t.entrants.firstWhere((e) => e.id != called.id);
    expect(g.t.callOn, isFalse);
    g.run(TournamentRules.callSec + 5);
    expect(g.t.bracket!.winners, b.winners);
    expect(TournamentRules.inPlay(g.t, called.id), isTrue);

    expect(g.send(other.playerId!, TourneyReadyAction(_tid, true)), isNotNull);
    g.run(1);
    expect(g.t.callOn, isTrue);
    g.run(TournamentRules.callSec + 1);
    expect(TournamentRules.inPlay(g.t, called.id), isFalse);
    expect(TournamentRules.gold(g.t.entrant(called.id)!, champion: false), 0);
    expect(g.t.bracket!.seats.values, everyElement(startsWith('duel_')));
    // It can't come back.
    expect(g.send(called.playerId!, TourneyLeaveAction(_tid)), isNull);
  });

  test('giving up the tournament loses the next fight without gold', () {
    final g = _Game(2);
    g.startAll(['h', 'p1']);
    for (final id in ['h', 'p1']) {
      expect(g.send(id, TourneyLeaveAction(_tid)), isNotNull);
      expect(g.send(id, TourneyLeaveAction(_tid)), isNull);
    }
    g.run(60);
    expect(g.t.phase, TourneyPhase.cooldown);
    expect(g.t.bracket!.champion, startsWith('duel_'));
    expect(g.town.renown.tourneys, 0, reason: 'nobody fought');
    expect(g.town.tourneyPrizes, isEmpty);
  });

  test('cancelling closes the duel without prizes', () {
    final g = _Game(2);
    g.startAll(['h', 'p1']);
    for (var i = 0; i < 100 && g.w.rooms[kArenaRoom] == null; i++) {
      for (final id in ['h', 'p1']) {
        g.send(id, TourneyReadyAction(_tid, true));
      }
      g.run(0.5);
    }
    expect(g.w.rooms[kArenaRoom], isNotNull);
    expect(g.send('p1', TourneyCancelAction(_tid)), isNull);
    expect(g.send('h', TourneyCancelAction(_tid)), isNotNull);
    expect(g.w.rooms.containsKey(kArenaRoom), isFalse);
    expect(g.w.town.players.keys, containsAll(['h', 'p1']));
    expect(g.town.tournament, isNull);
    expect(g.town.tourneyPrizes, isEmpty);
    expect(g.town.renown.tourneys, 0);
  });

  test('the test tournament asks for nothing and changes nothing', () {
    final g = _Game(2);
    final real = g.t;
    final renown = g.town.renown;
    expect(g.send('p1', const TourneyTestAction()), isNull);
    expect(g.send('h', const TourneyTestAction()), isNotNull);
    expect(g.send('h', const TourneyTestAction()), isNull);
    final id = g.town.tournamentTest!.id;
    final low = g.w.town.copy();
    low.players['h']!.profile = newProfile('Ana', 'guerrero');
    g.w.rooms[kTownRoom] = low;
    final profile = jsonEncode(low.players['h']!.profile.toJson());
    expect(g.send('h', TourneySignupAction(id)), isNotNull);
    expect(g.send('h', TourneyStartAction(id)), isNotNull);
    // Never both at once.
    expect(g.send('p1', TourneySignupAction(_tid)), isNotNull);
    g.run(0.25);
    expect(g.t.phase, TourneyPhase.ready);
    expect(g.send('p1', TourneyStartAction(_tid)), isNull);
    expect(g.send('h', TourneyLeaveAction(id)), isNotNull);
    g.run(60);
    expect(g.town.tournamentTest!.phase, TourneyPhase.cooldown);
    expect(g.t.id, real.id);
    // The new day's town tier (town_mood.md § 4.1) is not the
    // tournament's doing: everything else stays.
    Map<String, Object?> noTier(Map<String, Object?> j) => {...j}..remove('tr');
    expect(noTier(g.town.renown.toJson()), noTier(renown.toJson()));
    expect(g.town.tourneyPrizes, isEmpty);
    expect(jsonEncode(g.w.town.players['h']!.profile.toJson()), profile);
    expect(g.send('h', const TourneyTestAction()), isNotNull);
  });

  test('saving: every phase comes back; clients never get keys', () {
    final g = _Game(2);
    void check(_Game g) {
      final save = jsonDecode(jsonEncode(g.town.toJson())) as Map;
      final back = TownState.fromJson(save);
      for (final k in ['to', 'tot', 'tpz']) {
        expect(jsonEncode(back.toJson()[k]), jsonEncode(save[k]));
      }
      expect(back.tournament!.phase, g.t.phase);
      expect(back.tournament!.entrants.map((e) => e.key),
          g.t.entrants.map((e) => e.key));
      final sent = jsonEncode(g.town.farmJson());
      for (final c in ['a', 'b', 'c', 'e', 'f']) {
        expect(sent, isNot(contains(_key(c))));
      }
      final client = TownState.fromJson(jsonDecode(sent));
      expect(client.tournament!.seed, 0);
      for (final e in g.t.entrants) {
        expect(client.tournament!.byPlayer(e.playerId!)!.id, e.id);
      }
    }

    check(g);
    g.startAll(['h', 'p1']);
    check(g);
    g.run(8);
    check(g);

    // Closed and opened again in the middle: it goes on.
    final again = _Game(2)..setTown(TownState.fromJson(g.town.toJson()));
    again.run(0.25);
    expect(again.t.entrants.map((e) => e.playerId), ['h', 'p1']);
    again.play();
    check(again);
    expect(again.town.tourneyPrizes, isNotEmpty);

    // Damaged: dropped, but the prizes stay.
    final raw = jsonDecode(jsonEncode(again.town.toJson())) as Map;
    final good = raw['to'] as Map;
    for (final broken in <Object?>[
      5,
      {'id': 'x'},
      {...good, 'ph': 'running'},
      {...good, 'ph': 'other'},
      {...good, 'h': const <Object?>[]},
    ]) {
      final t = TownState.fromJson({...raw, 'to': broken});
      expect(t.tournament, isNull, reason: '$broken');
      expect(t.tourneyPrizes, hasLength(again.town.tourneyPrizes.length));
    }
  });

  test('NPC power follows the players (tournament.md § 5.3.1)', () {
    final rules = sessionEngine().duelNpcs;
    final n = kDuelNpcs.first;
    final full = rules.member(n);
    final none = rules.member(n, power: 0);
    final half = rules.member(n, power: 0.5);
    int passives(m) => m.build.passiveProgress.takenNodeIds.length;
    expect(passives(full), lessThanOrEqualTo(15));
    expect(passives(none), 0);
    expect(none.build.ascension.nodes, isEmpty);
    expect(passives(half), lessThan(passives(full)));
    expect(passives(half), greaterThan(0));
    // Attributes never change with the power.
    expect(none.build.attributes.values, full.build.attributes.values);
    // The measure: a full NPC is near 1, an empty one 0.
    expect(rules.power(full.build), greaterThan(0.8));
    expect(rules.power(none.build), 0);
    expect(rules.power(half.build), closeTo(0.5, 0.15));
    // NPCs sit below and above the average, the same for a seed.
    final ps = [for (final x in kDuelNpcs) DuelNpcRules.npcPower(x.id, 0.5, 7)];
    expect(ps.any((p) => p < 0.5), isTrue);
    expect(ps.any((p) => p > 0.5), isTrue);
    expect([for (final x in kDuelNpcs) DuelNpcRules.npcPower(x.id, 0.5, 7)],
        ps);
    expect(DuelNpcRules.npcPower(n.id, 1, 7), lessThanOrEqualTo(1));
  });

  test('NPC fighters: one kit each and the same result for a seed', () {
    final rules = sessionEngine().duelNpcs;
    expect(kDuelNpcs, hasLength(Bracket.size));
    expect({for (final n in kDuelNpcs) n.id}, hasLength(Bracket.size));
    expect({for (final n in kDuelNpcs) n.name}, hasLength(Bracket.size));
    final all = [for (final n in kDuelNpcs) rules.member(n)];
    for (final m in all) {
      expect(kAscensions[m.build.ascension.id]!.classId, m.build.classId);
      expect(m.build.passiveProgress.takenNodeIds, isNotEmpty);
    }
    final clock = Stopwatch()..start();
    for (var i = 0; i < 8; i++) {
      final (a, b) = (all[i], all[(i + 3) % 8]);
      expect(rules.firstWins(a, b, 40 + i), rules.firstWins(a, b, 40 + i));
    }
    // ignore: avoid_print
    print('NPC duel: ${clock.elapsedMilliseconds / 16} ms');
  });

  test('actions survive the trip', () {
    for (final a in <TourneyAction>[
      TourneySignupAction(_tid),
      TourneyLeaveAction(_tid),
      TourneyStartAction(_tid),
      TourneyCancelAction(_tid),
      TourneyReadyAction(_tid, false),
      TourneyPrizeAckAction(_tid),
      const TourneyTestAction(),
    ]) {
      final back = ActionJson.fromJson(ActionJson.toJson(a));
      expect(back.runtimeType, a.runtimeType);
      expect((back as TourneyAction).id, a.id);
    }
  });

  group('equipos (tournament.md § 14)', () {
    test('2 contra 2: torneo entero, oro para cada miembro que jugó', () {
      final g = _Game(3);
      final gold = {for (final p in g.w.allPlayers) p.id: p.profile.credits};
      expect(g.send('p1', TourneyFormatAction(_tid, 2)), isNull);
      expect(g.send('h', TourneyFormatAction(_tid, 2)), isNotNull);
      expect(g.send('h', TourneySignupAction(_tid)), isNotNull);
      final cap = g.t.byKey(_key('a'))!.id;
      expect(g.send('p1', TourneySignupAction(_tid, team: cap)), isNotNull);
      // Full team: nobody else joins it.
      expect(g.send('p2', TourneySignupAction(_tid, team: cap)), isNull);
      expect(g.send('p2', TourneySignupAction(_tid)), isNotNull);
      g.run(0.25);
      expect(g.t.phase, TourneyPhase.ready);
      expect(g.send('h', TourneyStartAction(_tid)), isNotNull);
      // Two human teams in the bracket: h + p1, and p2 with an NPC.
      final places = g.t.bracket!.places;
      expect(places.where(TourneyEntrant.isId), hasLength(2));
      var sawTeam = false;
      for (var i = 0; i < 4000 && g.t.phase == TourneyPhase.running; i++) {
        final b = g.w.rooms[kArenaRoom]?.battle;
        if (b?.state.duel case final d?) {
          if (d.fighters.length == 4) sawTeam = true;
        }
        if (b?.duel == null) {
          for (final e in g.t.entrants) {
            if (e.playerId != null && !e.ready) {
              g.send(e.playerId!, TourneyReadyAction(_tid, true));
            }
          }
        } else if (b!.wait <= 0 && b.endTimer == null) {
          final cur = b.duel!.seats[b.state.currentId]?.playerId;
          if (cur != null) g.send(cur, const BattleAction(AttackCommand()));
        }
        g.run(0.5);
      }
      expect(g.t.phase, TourneyPhase.cooldown);
      expect(sawTeam, isTrue);
      expect(g.t.bracket!.winners, hasLength(Bracket.fights));
      g.run(1);
      final champion = g.t.bracket!.champion;
      for (final e in g.t.entrants) {
        final p = g.w.town.players[e.playerId]!;
        expect(p.profile.credits - gold[p.id]!,
            TournamentRules.gold(e, champion: g.t.placeOf(e) == champion),
            reason: e.id);
      }
    });

    test('la modalidad solo cambia con la inscripción abierta', () {
      var s = const TournamentState(id: 'x', phase: TourneyPhase.signup);
      expect(TournamentRules.setSize(s, 4), isNull);
      expect(TournamentRules.setSize(s, 1), isNull);
      s = TournamentRules.setSize(s, 3)!;
      for (final (i, k) in [(0, 'a'), (1, 'b'), (2, 'c')]) {
        s = TournamentRules.signUp(s,
            key: _key(k),
            name: 'P$i',
            classId: 'guerrero',
            team: i == 0 ? null : 'h1')!;
      }
      expect(s.team('h1'), hasLength(3));
      // Down to 2: the third member signs up alone.
      s = TournamentRules.setSize(s, 2)!;
      expect(s.team('h1'), hasLength(2));
      expect(s.entrant('h3')!.team, isEmpty);
      expect(
          TournamentRules.setSize(
              s.copyWith(phase: TourneyPhase.running), 3),
          isNull);
    });

    test('los que van solos se reparten en serpiente por poder', () {
      var s = TournamentRules.setSize(
          const TournamentState(id: 'x', phase: TourneyPhase.signup), 2)!;
      for (var i = 0; i < 4; i++) {
        s = TournamentRules.signUp(s,
            key: _key('abcd'[i]), name: 'P$i', classId: 'guerrero')!;
      }
      final teams = TournamentRules.teams(
          s, {'h1': 40, 'h2': 30, 'h3': 20, 'h4': 10});
      expect([for (final g in teams) [for (final e in g) e.id]], [
        ['h1', 'h4'],
        ['h2', 'h3'],
      ]);
      final started = TournamentRules.start(s.copyWith(phase: TourneyPhase.ready),
          7, {'h1': 40, 'h2': 30, 'h3': 20, 'h4': 10})!;
      expect(started.entrant('h4')!.team, 'h1');
      expect(started.entrant('h3')!.team, 'h2');
      expect(started.bracket!.places.where(TourneyEntrant.isId).toSet(),
          {'h1', 'h2'});
    });

    test('se guarda: modalidad y equipo; lo viejo se lee como 1 contra 1', () {
      final s = TournamentRules.signUp(
          TournamentRules.signUp(
              TournamentRules.setSize(
                  TournamentState(id: _tid, phase: TourneyPhase.signup), 2)!,
              key: _key('a'),
              name: 'A',
              classId: 'guerrero')!,
          key: _key('b'),
          name: 'B',
          classId: 'mago',
          team: 'h1')!;
      for (final public in [true, false]) {
        final back = TournamentState.fromJson(
            jsonDecode(jsonEncode(s.toJson(public: public))))!;
        expect(back.size, 2);
        expect(back.entrant('h2')!.team, 'h1');
      }
      final old = s.toJson(public: false)..remove('sz');
      expect(TournamentState.fromJson(old)!.size, 1);
      for (final a in [
        TourneySignupAction(_tid, team: 'h1'),
        TourneyFormatAction(_tid, 3),
      ]) {
        final back = ActionJson.fromJson(ActionJson.toJson(a));
        expect(back.runtimeType, a.runtimeType);
      }
    });
  });

  test('bandos libres: una sola pelea 1 contra 2, sin llave ni premios', () {
    final g = _Game(2);
    expect(g.send('h', const TourneyTestAction()), isNotNull);
    final id = g.town.tournamentTest!.id;
    TournamentState t() => g.town.tournamentTest!;
    // Free sides are only for the test tournament.
    expect(g.send('h', TourneyFormatAction(_tid, 1, sizeB: 2)), isNull);
    expect(g.send('p1', TourneyFormatAction(id, 1, sizeB: 2)), isNull);
    expect(g.send('h', TourneyFormatAction(id, 1, sizeB: 2)), isNotNull);
    expect(g.send('h', TourneySignupAction(id)), isNotNull);
    // Side A is full: p1 goes to side B.
    expect(g.send('p1', TourneySignupAction(id)), isNull);
    expect(g.send('p1', TourneySignupAction(id, team: TourneyEntrant.sideB)),
        isNotNull);
    final gold = {for (final p in g.w.allPlayers) p.id: p.profile.credits};
    expect(g.send('h', TourneyStartAction(id)), isNotNull);
    expect(t().phase, TourneyPhase.running);
    expect(t().bracket, isNull);
    final duel = g.w.rooms[kArenaRoom]!.battle!.state.duel!;
    expect(duel.fighters.length, 3);
    for (var i = 0; i < 4000 && t().phase == TourneyPhase.running; i++) {
      final b = g.w.rooms[kArenaRoom]?.battle;
      if (b?.duel != null && b!.wait <= 0 && b.endTimer == null) {
        final cur = b.duel!.seats[b.state.currentId]?.playerId;
        if (cur != null) g.send(cur, const BattleAction(AttackCommand()));
      }
      g.run(0.5);
    }
    expect(t().phase, TourneyPhase.cooldown);
    g.run(1);
    for (final p in g.w.allPlayers) {
      expect(p.profile.credits, gold[p.id]);
    }
    expect(g.town.tourneyPrizes, isEmpty);
    final back = TournamentState.fromJson(
        jsonDecode(jsonEncode(t().toJson(public: false))))!;
    expect((back.size, back.sizeB), (1, 2));
  });
}
