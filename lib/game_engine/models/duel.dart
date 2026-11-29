/// Why a duel ended (docs/specs/tournament.md § 5.1).
enum DuelEnd {
  /// The rival fell.
  ko,

  /// Both fell in the same action: real damage, then the seed.
  doubleKo,
  surrender,

  /// Too many turns in a row without playing.
  idle,

  /// Turn limit: HP share, real damage, then the seed.
  limit,

  /// The rival never came back (§ 6.2).
  forfeit,
}

/// What the rules track of each duel fighter.
class DuelFighter {
  DuelFighter({
    this.turns = 0,
    this.dealt = 0,
    this.idle = 0,
    this.lost = 0,
    this.actions = 0,
  });

  /// Own turns completed or lost (extra turns don't count).
  int turns;

  /// Real HP taken from the rival (no overkill, shields or summons).
  int dealt;

  /// Turns in a row that ran out of time.
  int idle;

  /// Turns in a row lost to control.
  int lost;

  /// Actions chosen: at least one makes it a fight that was played (§ 8).
  int actions;

  DuelFighter copy() => DuelFighter(
      turns: turns, dealt: dealt, idle: idle, lost: lost, actions: actions);
}

/// A 1v1 between player kits. It lives in the battle, never in the
/// engine, which every room shares.
class DuelState {
  DuelState({
    required this.seed,
    required this.first,
    required this.fighters,
    this.winner,
    this.end,
  });

  final int seed;

  /// Who wins every tie: equal turn order and the last tiebreaker.
  final String first;
  final Map<String, DuelFighter> fighters;
  String? winner;
  DuelEnd? end;

  DuelState copy() => DuelState(
        seed: seed,
        first: first,
        fighters: {for (final e in fighters.entries) e.key: e.value.copy()},
        winner: winner,
        end: end,
      );
}
