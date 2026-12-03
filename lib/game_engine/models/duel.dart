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

/// Who plays a duel fighter (docs/specs/tournament.md § 6).
class DuelSeat {
  DuelSeat({this.npc = false, this.playerId, this.away = 0, this.out = false});

  final bool npc;

  /// Connection in control; `null` for an NPC or while its owner is away.
  String? playerId;

  /// Seconds left to come back, for the whole fight.
  double away;

  /// Its fighter already fell for being away (§ 14): nobody waits for it.
  bool out;

  bool get missing => !npc && !out && playerId == null;

  DuelSeat copy() =>
      DuelSeat(npc: npc, playerId: playerId, away: away, out: out);
}

/// The room side of a duel: the fight never knows about connections, it
/// only has the fixed fighters [a] and [b].
class DuelMatch {
  DuelMatch({
    required this.fight,
    required this.seats,
    required this.turnSec,
    this.clockOn = true,
    this.done = false,
  });

  static const a = 'f0', b = 'f1';

  /// Late messages of another fight do nothing.
  final String fight;
  final Map<String, DuelSeat> seats;

  /// Seconds of each turn.
  final double turnSec;

  /// Somebody signed up is in the arena: the time to come back runs.
  bool clockOn;

  /// The final pause is over: the arena can close.
  bool done;

  bool get paused => seats.values.any((s) => s.missing);

  /// The fighter [playerId] controls, or `null` (a spectator).
  String? fighterOf(String playerId) {
    for (final e in seats.entries) {
      if (!e.value.npc && e.value.playerId == playerId) return e.key;
    }
    return null;
  }

  DuelMatch copy() => DuelMatch(
        fight: fight,
        seats: {for (final e in seats.entries) e.key: e.value.copy()},
        turnSec: turnSec,
        clockOn: clockOn,
        done: done,
      );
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
