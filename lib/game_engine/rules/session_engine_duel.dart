part of 'session_engine.dart';

// The arena (docs/specs/tournament.md § 6): turns, pause and end of a
// duel. Only battles with a `SessionBattle.duel` get here; nothing of it
// reaches the players' characters.

extension _DuelOp on _Op {
  bool duelCommand(SessionPlayer p, BattleCommand cmd) {
    final b = s.battle!, m = b.duel!;
    final id = m.fighterOf(p.id);
    if (id == null ||
        m.paused ||
        b.wait > 0 ||
        b.endTimer != null ||
        b.state.currentId != id) {
      return false;
    }
    return _duelPlay(b, id, cmd);
  }

  bool _duelPlay(SessionBattle b, String id, BattleCommand cmd) {
    final step = e.battles.command(b.state, id, cmd);
    if (step == null) return false;
    _duelStep(b, step, pause: cmd is UltimateCommand ? 2.3 : 0.8);
    return true;
  }

  /// Giving up works at any time, also in a pause.
  bool duelSurrender(SessionPlayer p, String fight) {
    final b = s.battle, m = b?.duel;
    if (b == null || m == null || m.fight != fight || b.endTimer != null) {
      return false;
    }
    final id = m.fighterOf(p.id);
    final step = id == null ? null : e.battles.concedeDuel(b.state, id);
    if (step == null) return false;
    _duelStep(b, step);
    return true;
  }

  void _duelStep(SessionBattle b, BattleStep step, {double pause = 0}) {
    final cur = b.state.currentId;
    b
      ..state = step.state
      ..wait = pause;
    if (step.state.currentId != cur || pause > 0) b.turnTime = 0;
    if (step.events.isNotEmpty) events.add(BattleStepEvent(step.events));
    if (step.state.ended && b.endTimer == null) {
      final hold = battleCinematicHold(step.events, e.cinematics);
      b
        ..endHold = hold
        ..endTimer = DuelRules.endSec + hold;
    }
  }

  void duelTick(double dt) {
    final b = s.battle!, m = b.duel!;
    if (b.endTimer case final end?) {
      b.endTimer = end - dt;
      if (b.endHold > 0) b.endHold = math.max(0, b.endHold - dt);
      // `WorldEngine` closes the arena.
      if (b.endTimer! <= 0) m.done = true;
      return;
    }
    if (m.paused) {
      _duelAway(b, m, dt);
      return;
    }
    if (b.wait > 0) {
      b.wait -= dt;
      return;
    }
    final cur = b.state.current;
    if (cur == null || !cur.alive) {
      if (cur != null) b.state = b.state.copy()..currentId = null;
      final step = e.battles.nextTurn(b.state);
      _duelStep(b, step, pause: step.events.isEmpty ? 0 : 0.9);
      return;
    }
    if (!cur.isPlayer) {
      final step = e.battles.enemyTurn(b.state);
      _duelStep(b, step ?? BattleStep(b.state.copy()..currentId = null, const []),
          pause: 0.8);
      return;
    }
    if (m.seats[cur.id]?.npc ?? false) {
      final pick = CompanionAi(catalog).choose(b.state, cur.id);
      for (final cmd in [
        if (pick != null) pick,
        ...CompanionAi.fallbacks,
      ]) {
        if (_duelPlay(b, cur.id, cmd)) return;
      }
      _duelTimeout(b);
      return;
    }
    b.turnTime += dt;
    if (b.turnTime > m.turnSec) _duelTimeout(b);
  }

  void _duelTimeout(SessionBattle b) {
    final step = e.battles.timeout(b.state);
    if (step != null) _duelStep(b, step, pause: 0.8);
  }

  /// Time to come back (§ 6.2): it only runs with somebody signed up in
  /// the arena. Out of time, the rival wins.
  void _duelAway(SessionBattle b, DuelMatch m, double dt) {
    if (!m.clockOn) return;
    final gone = [
      for (final e in m.seats.entries)
        if (e.value.missing) e
    ];
    for (final g in gone) {
      g.value.away = math.max(0, g.value.away - dt);
    }
    final out = [
      for (final g in gone)
        if (g.value.away <= 0) g.key
    ];
    if (out.isEmpty) return;
    final step = out.length == m.seats.length
        ? e.battles.abandonDuel(b.state)
        : e.battles.concedeDuel(b.state, out.first, end: DuelEnd.forfeit);
    // A teammate is still up: only this fighter fell (§ 14).
    if (step != null && !step.state.ended) m.seats[out.first]!.out = true;
    if (step != null) _duelStep(b, step);
  }
}
