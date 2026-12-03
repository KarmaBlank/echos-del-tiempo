part of 'world_engine.dart';

// The Coliseum on the host (docs/specs/tournament.md § 2–4 and § 8). The
// bracket lives in the town; only clocks live in `SessionWorld`.

extension _TourneyOp on _W {
  TournamentState? _tourney(bool test) =>
      test ? w.town.town.tournamentTest : w.town.town.tournament;

  void _setTown(TownState t) {
    if (identical(t, w.town.town)) return;
    w.rooms[kTownRoom] = w.town.copy()..town = t;
    _share(kTownRoom);
  }

  void _setTourney(bool test, TournamentState? s) => _setTown(test
      ? w.town.town.copyWith(tournamentTest: () => s)
      : w.town.town.copyWith(tournament: () => s));

  /// The one being played: the real one and the test never run together.
  (bool, TournamentState)? _running() {
    for (final test in const [false, true]) {
      final s = _tourney(test);
      if (s != null && s.phase == TourneyPhase.running) return (test, s);
    }
    return null;
  }

  // ---- actions ----

  bool tourneyAction(String key, SessionPlayer p, TourneyAction a) {
    if (p.isCompanion || w.town.pausedBy != null) return false;
    final own = w.duelKeyOf(p.id);
    final owner = w.town.ownerId == p.id;
    if (a is TourneyTestAction) {
      final now = _tourney(true);
      if (!owner || (now != null && now.phase != TourneyPhase.cooldown)) {
        return false;
      }
      _setTourney(true,
          TournamentState(id: DuelKey.create(), phase: TourneyPhase.ready));
      return true;
    }
    if (a is TourneyPrizeAckAction) {
      final t = w.town.town;
      if (own == null || !p.profile.tourneyPrizes.containsKey(a.id)) {
        return false;
      }
      final left = [
        for (final x in t.tourneyPrizes)
          if (x.id != a.id || x.key != own) x
      ];
      if (left.length == t.tourneyPrizes.length) return false;
      _setTown(t.copyWith(tourneyPrizes: left));
      return true;
    }
    // Late messages of another tournament do nothing.
    final bool test;
    if (_tourney(false)?.id == a.id) {
      test = false;
    } else if (_tourney(true)?.id == a.id) {
      test = true;
    } else {
      return false;
    }
    final s = _tourney(test)!;
    if (a is TourneyCancelAction) {
      if (!owner) return false;
      final next = test
          ? w.town.town.copyWith(tournamentTest: () => null)
          : TournamentRules.cancel(w.town.town);
      if (next == null) return false;
      if (s.phase == TourneyPhase.running) _closeArena(s);
      _setTown(next);
      return true;
    }
    if (own == null) return false;
    final me = s.byKey(own);
    switch (a) {
      case TourneySignupAction():
        if (!test &&
            !DuelRules.canEnter(
                classId: p.profile.classId,
                level: p.profile.level,
                ascension: p.profile.ascension)) {
          return false;
        }
        final next = TournamentRules.signUp(s,
            key: own,
            name: p.name,
            classId: p.profile.classId,
            team: a.team);
        if (next == null) return false;
        _setTourney(test, next);
        return true;
      case TourneyFormatAction(:final size, :final sizeB):
        if (!owner || (sizeB > 0 && !test)) return false;
        final next = sizeB > 0
            ? TournamentRules.setFree(s, size, sizeB)
            : TournamentRules.setSize(s, size);
        if (next == null) return false;
        _setTourney(test, next);
        return true;
      case TourneyLeaveAction():
        final next = TournamentRules.leave(s, own);
        if (next == null) return false;
        final arena = w.rooms[kArenaRoom];
        final duel = arena?.battle?.duel;
        if (duel != null &&
            duel.fight == s.fight &&
            duel.fighterOf(p.id) != null &&
            arena!.battle!.endTimer == null) {
          final step =
              engine.apply(arena, p.id, DuelSurrenderAction(duel.fight));
          if (step == null) return false;
          put(kArenaRoom, step);
        }
        _setTourney(test, next);
        return true;
      case TourneyStartAction() when s.free:
        return me != null && test && _startFree(s);
      case TourneyStartAction():
        if (me == null ||
            !TournamentRules.teams(s)
                .take(Bracket.size)
                .any((g) => g.any((e) => e.id == me.id)) ||
            _running() != null ||
            w.rooms.containsKey(kArenaRoom)) {
          return false;
        }
        final next =
            TournamentRules.start(s, engine.tourneySeed(), _powers(s));
        if (next == null) return false;
        w
          ..tourneyWait = TournamentRules.revealSec
          ..tourneyCall = TournamentRules.callSec;
        _setTourney(test, next);
        return true;
      case TourneyReadyAction(:final ready):
        if (me == null ||
            s.phase != TourneyPhase.running ||
            me.ready == ready ||
            (ready && !_free(p.id))) {
          return false;
        }
        _setTourney(test, s.withEntrant(me.copyWith(ready: ready)));
        return true;
      default:
        return false;
    }
  }

  /// Cancelled: the duel ends without a result.
  void _closeArena(TournamentState s) {
    final r = w.rooms[kArenaRoom];
    final m = r?.battle?.duel;
    if (r == null || m == null || m.fight != s.fight) return;
    final n = r.copy();
    n.battle!.duel!.done = true;
    w.rooms[kArenaRoom] = n;
  }

  // ---- every step ----

  /// After any change: the finished duel, who is connected and prizes.
  void tourneySync() {
    final run = _running();
    final done = w.duelResult;
    if (run != null && run.$2.free) {
      // One fight, no prizes (§ 14): over when its arena closes.
      if (done != null && done.fight == run.$2.fight) w.takeDuel();
      if (!w.rooms.containsKey(kArenaRoom)) {
        _setTourney(run.$1, run.$2.copyWith(phase: TourneyPhase.cooldown));
      }
    } else if (run != null && done != null && done.fight == run.$2.fight) {
      w.takeDuel();
      final (test, s) = run;
      final (a, b) = s.bracket!.pair(s.bracket!.current!)!;
      _result(test, s, done.winner == DuelMatch.a ? a : b, {
        for (final k in done.played)
          if (s.byKey(k) case final e?) e.id
      });
    }
    for (final test in const [false, true]) {
      final s = _tourney(test);
      if (s == null) continue;
      var changed = false;
      final now = [
        for (final e in s.entrants)
          () {
            final id = e.key.isEmpty ? null : w.playerOfKey(e.key);
            final ready = e.ready &&
                id != null &&
                s.phase == TourneyPhase.running &&
                _free(id);
            if (id == e.playerId && ready == e.ready) return e;
            changed = true;
            return e.copyWith(playerId: () => id, ready: ready);
          }()
      ];
      final b = w.rooms[kArenaRoom]?.battle;
      final live = s.fight != null &&
          b?.duel?.fight == s.fight &&
          b!.endTimer == null;
      if (changed || live != s.live) {
        _setTourney(test, s.copyWith(entrants: now, live: live));
      }
    }
    _prizes();
  }

  void _result(bool test, TournamentState s, String winner, Set<String> played) {
    final next = TournamentRules.result(
        s, s.bracket!.current!, winner, played);
    if (next == null) return;
    w
      ..tourneyWait = TournamentRules.revealSec
      ..tourneyCall = TournamentRules.callSec;
    _setTourney(test, next);
    if (next.bracket!.champion == null) return;
    if (test) {
      _setTourney(true, next.copyWith(phase: TourneyPhase.cooldown));
    } else {
      _setTown(TournamentRules.finish(w.town.town));
    }
  }

  /// Pays what is pending: the gold and its receipt in the same change.
  void _prizes() {
    final t = w.town.town;
    if (t.tourneyPrizes.isEmpty) return;
    var moved = false;
    final now = <TourneyPrize>[];
    for (final x in t.tourneyPrizes) {
      final id = w.playerOfKey(x.key);
      if (id != x.playerId) moved = true;
      now.add(id == x.playerId ? x : x.at(id));
      if (id == null || !_free(id)) continue;
      final room = w.roomOf(id)!;
      final p = w.rooms[room]!.players[id]!;
      if (p.profile.tourneyPrizes.containsKey(x.id)) continue;
      final c = w.rooms[room]!.copy();
      c.players[id]!.profile = p.profile.copyWith(
          credits: p.profile.credits + x.gold,
          tourneyPrizes: {...p.profile.tourneyPrizes, x.id: x.champion});
      w.rooms[room] = c;
    }
    if (moved) _setTown(w.town.town.copyWith(tourneyPrizes: now));
  }

  void tourneyTick(double dt) {
    if (w.town.pausedBy != null) return;
    _setTown(TournamentRules.step(w.town.town, DuelKey.create));
    final run = _running();
    if (run == null || run.$2.free || w.rooms.containsKey(kArenaRoom)) return;
    if (w.tourneyWait > 0) {
      w.tourneyWait -= dt;
      return;
    }
    final (test, s) = run;
    final (a, b) = s.bracket!.pair(s.bracket!.current!)!;
    final sides = [a, b];
    final left = [
      for (final id in sides)
        if (TournamentRules.placeOut(s, id)) id
    ];
    if (left.length == 1) {
      _result(test, s, left.first == a ? b : a, const {});
      return;
    }
    if (left.isNotEmpty) {
      _replace(test, s, left);
      return;
    }
    final (ra, rb) = _rosters(s, a, b);
    final humans = [
      for (final (e, _) in [...ra, ...rb])
        if (e != null) e
    ];
    if (humans.isEmpty) {
      final wins = engine.duelNpcs.firstWins(_npc(a), _npc(b), _fightSeed(s));
      _result(test, s, wins ? a : b, const {});
      return;
    }
    if (humans.every((e) => e.ready)) {
      if (startDuel(s.fight!, [for (final (_, d) in ra) d],
          [for (final (_, d) in rb) d], _fightSeed(s),
          {for (final e in s.entrants) if (e.key.isNotEmpty) e.key})) {
        _setTourney(
            test,
            s.copyWith(callLeft: () => null, callOn: false, entrants: [
              for (final e in s.entrants) e.copyWith(ready: false)
            ]));
      }
      return;
    }
    // The call (§ 4): it only runs while someone else signed up waits.
    final missing = [
      for (final e in humans)
        if (!e.ready) e.id
    ];
    final on = s.entrants.any((e) => e.ready && !missing.contains(e.id));
    final call =
        (w.tourneyCall ?? TournamentRules.callSec) - (on ? dt : 0);
    w.tourneyCall = call;
    if (call <= 0) {
      if (s.size == 1) {
        _replace(test, s, missing);
      } else {
        // Teams (§ 14): whoever is missing is out and an NPC fills in;
        // a team with nobody left loses its place next step.
        var n = s.copyWith(callLeft: () => null, callOn: false);
        for (final id in missing) {
          n = n.withEntrant(n.entrant(id)!.copyWith(out: true, ready: false));
        }
        w.tourneyCall = TournamentRules.callSec;
        _setTourney(test, n);
      }
    } else if (on != s.callOn || s.callLeft == null) {
      _setTourney(test,
          s.copyWith(callOn: on, callLeft: call.ceil));
    }
  }

  void _replace(bool test, TournamentState s, List<String> ids) {
    var n = s.copyWith(callLeft: () => null, callOn: false);
    for (final id in ids) {
      n = TournamentRules.replace(n, id) ?? n;
    }
    w
      ..tourneyWait = TournamentRules.revealSec
      ..tourneyCall = TournamentRules.callSec;
    _setTourney(test, n);
  }

  /// NPC [id] with its build scaled to the average power of the players
  /// signed up that are here now (tournament.md § 5.3.1); with nobody
  /// here, full builds.
  BattlePartyMember _npc(String id) {
    final def = duelNpc(id) ?? kDuelNpcs.first;
    final s = _running()?.$2;
    final powers = <double>[
      for (final e in s?.entrants ?? const <TourneyEntrant>[])
        if (e.key.isNotEmpty)
          if (w.playerOfKey(e.key) case final pid?)
            if (w.rooms[w.roomOf(pid)]?.players[pid] case final p?)
              engine.duelNpcs.power(engine.partyMember(p).build),
    ];
    if (powers.isEmpty || s == null) return engine.duelNpcs.member(def);
    final avg = powers.reduce((a, b) => a + b) / powers.length;
    return engine.duelNpcs
        .member(def, power: DuelNpcRules.npcPower(def.id, avg, s.seed));
  }

  /// Free sides (§ 14): both sides with NPCs in the gaps, straight to
  /// the arena. Everyone signed up must be here and free.
  bool _startFree(TournamentState s) {
    if (_running() != null || w.rooms.containsKey(kArenaRoom)) return false;
    final next = TournamentRules.startFree(s, engine.tourneySeed());
    if (next == null) return false;
    final spare = [for (final n in kDuelNpcs) n.id];
    var k = next.seed.abs();
    List<DuelSide> side(bool b) => [
          for (final e in TournamentRules.freeSide(s, b)) DuelSide.human(e.key),
          for (var i = TournamentRules.freeSide(s, b).length;
              i < (b ? s.sizeB : s.size);
              i++)
            DuelSide.npc(_npc(spare[k++ % spare.length])),
        ];
    if (!startDuel(next.fight!, side(false), side(true),
        next.seed & 0x7FFFFFFF, {for (final e in s.entrants) e.key})) {
      return false;
    }
    _setTourney(true, next);
    return true;
  }

  /// Power of each entrant here now, to share out the teams (§ 14).
  Map<String, double> _powers(TournamentState s) => {
        for (final e in s.entrants)
          if (e.key.isNotEmpty)
            if (w.playerOfKey(e.key) case final pid?)
              if (w.rooms[w.roomOf(pid)]?.players[pid] case final p?)
                e.id: engine.duelNpcs.power(engine.partyMember(p).build),
      };

  /// Both sides of the current fight (§ 14), fighter order: the humans
  /// of the team still in, then NPCs up to the size. NPC places bring
  /// their own NPC first. No NPC appears twice in one fight.
  (List<(TourneyEntrant?, DuelSide)>, List<(TourneyEntrant?, DuelSide)>)
      _rosters(TournamentState s, String a, String b) {
    final used = <String>{
      for (final id in [a, b])
        if (s.entrant(id) == null) id
    };
    final spare = [
      for (final n in kDuelNpcs)
        if (!used.contains(n.id)) n.id
    ];
    final start = spare.isEmpty ? 0 : s.seed.abs() % spare.length;
    var k = 0;
    List<(TourneyEntrant?, DuelSide)> side(String place) {
      final out = <(TourneyEntrant?, DuelSide)>[];
      if (s.entrant(place) == null) {
        out.add((null, DuelSide.npc(_npc(place))));
      } else {
        for (final e in s.team(place)) {
          if (!e.out && out.length < s.size) {
            out.add((e, DuelSide.human(e.key)));
          }
        }
      }
      while (out.length < s.size && spare.isNotEmpty) {
        final id = spare[(start + k++) % spare.length];
        out.add((null, DuelSide.npc(_npc(id))));
      }
      return out;
    }

    return (side(a), side(b));
  }

  int _fightSeed(TournamentState s) =>
      (s.seed + s.bracket!.current! * 7919) & 0x7FFFFFFF;
}
