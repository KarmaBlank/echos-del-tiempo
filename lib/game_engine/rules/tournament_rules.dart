import '../data/duel_npc_catalog.dart';
import '../data/renown_catalog.dart';
import '../data/tuning_catalog.dart';
import '../models/tournament.dart';
import '../models/world_save.dart';
import 'bracket_rules.dart';
import 'renown_rules.dart';

enum TourneyReqKind { resident, friendship, renown }

/// One requirement to open the tournament and how far it is.
class TourneyReq {
  const TourneyReq(this.kind, this.have, this.need);
  final TourneyReqKind kind;
  final int have, need;
  bool get met => have >= need;
}

/// The tournament from sign-up to its prizes (docs/specs/tournament.md
/// § 2–4 and § 8). Pure: `WorldEngine` runs it on the host.
abstract final class TournamentRules {
  static TuningDef get _t => tuning(TuningId.tourney);
  static double get callSec => _t.d('callSec');
  static double get revealSec => _t.d('revealSec');
  static int get goldEntry => _t.i('goldEntry');
  static int get goldWin => _t.i('goldWin');
  static int get goldChampion => _t.i('goldChampion');

  /// More than enough for the 8 places and their waiting list.
  static const maxEntrants = 32;

  /// Its requirements, sign-up days and wait.
  static TownEventDef? def([RenownConfig? cfg]) => (cfg ?? kRenown)
      .events
      .where((e) => e.kind == TownEventKind.tournament)
      .firstOrNull;

  static List<TourneyReq> requirements(TownState t, [RenownConfig? cfg]) {
    final d = def(cfg);
    if (d == null) return const [];
    final r = t.resident(d.proposer);
    return [
      TourneyReq(TourneyReqKind.resident, r.invited ? 1 : 0, 1),
      TourneyReq(TourneyReqKind.friendship, r.rep, d.minRep),
      TourneyReq(
          TourneyReqKind.renown, RenownRules.score(t, cfg), d.minRenown),
    ];
  }

  /// Days left of the wait between tournaments.
  static int waitDays(TownState t, [RenownConfig? cfg]) {
    final d = def(cfg);
    final last = d == null ? null : t.renown.held[d.id];
    if (last == null) return 0;
    final left = d!.cooldown - (t.sky.day - last);
    return left < 0 ? 0 : left;
  }

  /// What time changes on its own: opening, being ready and the wait.
  /// Also moves an accepted tournament of the old system here (§ 10).
  /// Returns [t] itself when nothing changes.
  static TownState step(TownState t, String Function() newId,
      [RenownConfig? cfg]) {
    final d = def(cfg);
    final day = t.sky.day;
    if (d == null || day <= 0) return t;
    final s = t.tournament;
    final old = t.renown.scheduled[d.id];
    if (old != null) {
      final renown = t.renown
          .copyWith(scheduled: {...t.renown.scheduled}..remove(d.id));
      return s != null && s.phase != TourneyPhase.cooldown
          ? t.copyWith(renown: renown)
          : t.copyWith(
              renown: renown,
              tournament: () => TournamentState(
                  id: newId(), phase: TourneyPhase.signup, openDay: old));
    }
    if (s == null || s.phase == TourneyPhase.cooldown) {
      if (waitDays(t, cfg) > 0) return t;
      if (requirements(t, cfg).every((r) => r.met)) {
        return t.copyWith(
            tournament: () => TournamentState(
                id: newId(),
                phase: TourneyPhase.signup,
                openDay: day + (d.delay < 1 ? 1 : d.delay)));
      }
      return s == null ? t : t.copyWith(tournament: () => null);
    }
    if (s.phase == TourneyPhase.signup &&
        s.entrants.isNotEmpty &&
        day >= s.openDay) {
      return t.copyWith(
          tournament: () => s.copyWith(phase: TourneyPhase.ready));
    }
    if (s.phase == TourneyPhase.ready && s.entrants.isEmpty) {
      return t.copyWith(
          tournament: () => s.copyWith(phase: TourneyPhase.signup));
    }
    return t;
  }

  static bool isOpen(TournamentState s) =>
      s.phase == TourneyPhase.signup || s.phase == TourneyPhase.ready;

  /// Fighters per side (§ 14), only while sign-up is open. Teams that
  /// no longer fit split up: their members sign up alone.
  static TournamentState? setSize(TournamentState s, int size) {
    if (!isOpen(s) ||
        size < 1 ||
        size > TournamentState.maxSize ||
        (size == s.size && !s.free)) {
      return null;
    }
    final seen = <String, int>{};
    final base = [
      for (final e in s.entrants)
        if (e.team == TourneyEntrant.sideB) e.copyWith(team: '') else e
    ];
    return s.copyWith(size: size, sizeB: 0, entrants: [
      for (final e in base)
        if (e.team.isEmpty)
          e
        else if ((seen[e.team] = (seen[e.team] ?? 1) + 1) <= size)
          e
        else
          e.copyWith(team: '')
    ]);
  }

  /// [team]: the captain to fight with (§ 14); `null` signs up alone.
  static TournamentState? signUp(TournamentState s,
      {required String key,
      required String name,
      required String classId,
      String? team}) {
    if (!isOpen(s) ||
        key.isEmpty ||
        s.byKey(key) != null ||
        s.entrants.length >= maxEntrants) {
      return null;
    }
    if (s.free) {
      final b = team == TourneyEntrant.sideB;
      if (team != null && !b) return null;
      if (freeSide(s, b).length >= (b ? s.sizeB : s.size)) return null;
    } else if (team != null) {
      final cap = s.entrant(team);
      if (s.size < 2 ||
          cap == null ||
          cap.team.isNotEmpty ||
          s.team(team).length >= s.size) {
        return null;
      }
    }
    return s.copyWith(next: s.next + 1, entrants: [
      ...s.entrants,
      TourneyEntrant(
          id: 'h${s.next}',
          name: name,
          classId: classId,
          key: key,
          team: team ?? ''),
    ]);
  }

  /// Free sides (§ 14): [a] against [b], one fight. Everyone signed up
  /// goes back to side A.
  static TournamentState? setFree(TournamentState s, int a, int b) {
    const max = TournamentState.maxSize;
    if (!isOpen(s) || a < 1 || b < 1 || a > max || b > max) return null;
    if (s.free && s.size == a && s.sizeB == b) return null;
    final keep = s.entrants.take(a).toList();
    return s.copyWith(size: a, sizeB: b, entrants: [
      for (final e in keep) e.copyWith(team: '')
    ]);
  }

  /// The humans on side A, or on side B with [b].
  static List<TourneyEntrant> freeSide(TournamentState s, bool b) => [
        for (final e in s.entrants)
          if ((e.team == TourneyEntrant.sideB) == b) e
      ];

  /// The free fight starts (it has no bracket).
  static TournamentState? startFree(TournamentState s, int seed) =>
      s.phase != TourneyPhase.ready || !s.free
          ? null
          : s.copyWith(
              phase: TourneyPhase.running,
              seed: seed,
              entrants: [for (final e in s.entrants) e.copyWith(ready: false)]);

  /// The teams that play, captain first, from the sign-up list (§ 14):
  /// teams in sign-up order; those who came alone fill the incomplete
  /// ones and then make new ones, strongest first in snake order so the
  /// power is shared out. [power]: entrant id → power (missing = 0).
  static List<List<TourneyEntrant>> teams(TournamentState s,
      [Map<String, double> power = const {}]) {
    final groups = <List<TourneyEntrant>>[];
    final solo = <TourneyEntrant>[];
    for (final e in s.entrants) {
      if (e.team.isNotEmpty) continue;
      final mates = s.team(e.id);
      if (s.size > 1 && mates.length == 1) {
        solo.add(e);
      } else {
        groups.add(mates.take(s.size).toList());
      }
    }
    solo.sort((a, b) => (power[b.id] ?? 0).compareTo(power[a.id] ?? 0));
    final open = [
      for (final g in groups)
        if (g.length < s.size) g
    ];
    final newTeams = (solo.length -
            open.fold(0, (n, g) => n + s.size - g.length) +
            s.size -
            1) ~/
        s.size;
    for (var i = 0; i < newTeams; i++) {
      final g = <TourneyEntrant>[];
      groups.add(g);
      open.add(g);
    }
    // Snake order over the teams with room: 0, 1, … n-1, n-1, … 0, …
    var k = 0;
    for (final e in solo) {
      if (open.every((g) => g.length >= s.size)) break;
      while (true) {
        final n = open.length, pos = k % n;
        final idx = (k ~/ n).isEven ? pos : n - 1 - pos;
        k++;
        if (open[idx].length < s.size) {
          open[idx].add(e);
          break;
        }
      }
    }
    return [
      for (final g in groups)
        if (g.isNotEmpty) g
    ];
  }

  /// Before it starts, out of the list; later, it loses its next fight.
  static TournamentState? leave(TournamentState s, String key) {
    final e = s.byKey(key);
    if (e == null) return null;
    if (isOpen(s)) {
      return s.copyWith(entrants: [
        for (final o in s.entrants)
          if (o.id != e.id) o
      ]);
    }
    return s.phase != TourneyPhase.running || e.out || !inPlay(s, e.id)
        ? null
        : s.withEntrant(e.copyWith(out: true, ready: false));
  }

  /// The bracket is set and the waiting list ends.
  static TournamentState? start(TournamentState s, int seed,
      [Map<String, double> power = const {}]) {
    if (s.phase != TourneyPhase.ready) return null;
    final groups = teams(s, power).take(Bracket.size).toList();
    final bracket = Bracket.draw([for (final g in groups) g.first.id],
        [for (final n in kDuelNpcs) n.id], seed);
    return bracket == null
        ? null
        : s.copyWith(
            phase: TourneyPhase.running,
            entrants: [
              for (final g in groups)
                for (final e in g)
                  e.copyWith(
                      ready: false,
                      team: e.id == g.first.id ? '' : g.first.id)
            ],
            seed: seed,
            bracket: bracket);
  }

  /// A place gives up when every human of its team did (§ 14).
  static bool placeOut(TournamentState s, String place) {
    final t = s.team(place);
    return t.isNotEmpty && t.every((e) => e.out);
  }

  /// Whether [id] can still win.
  static bool inPlay(TournamentState s, String id) {
    final b = s.bracket;
    final now = b?.current;
    if (b == null || now == null) return false;
    final team = s.entrant(id)?.team ?? '';
    if (team.isNotEmpty) id = team;
    if (b.seats.values.contains(id)) {
      return !_lost(b, id);
    }
    if (!b.places.contains(id) || _lost(b, id)) return false;
    // Replaced: someone else has the seat it had.
    for (final e in b.seats.entries) {
      final (fight, side) = e.key;
      final had = fight < 4
          ? b.places[fight * 2 + side]
          : b.winners.elementAtOrNull((fight - 4) * 2 + side);
      if (had == id) return false;
    }
    return true;
  }

  static bool _lost(Bracket b, String id) {
    for (var f = 0; f < b.winners.length; f++) {
      final p = b.pair(f);
      if (p != null && (p.$1 == id || p.$2 == id) && b.winners[f] != id) {
        return true;
      }
    }
    return false;
  }

  /// Saves the current fight, once. [played]: who chose an action in it;
  /// empty when there was no duel.
  static TournamentState? result(
      TournamentState s, int fight, String winner, Set<String> played) {
    final b =
        s.phase != TourneyPhase.running ? null : s.bracket?.result(fight, winner);
    if (b == null) return null;
    return s.copyWith(
        bracket: b,
        callLeft: () => null,
        callOn: false,
        entrants: [
          for (final e in s.entrants)
            e.copyWith(
                ready: false,
                fought: e.fought || played.contains(e.id),
                wins: e.wins +
                    (s.placeOf(e) == winner && played.contains(e.id) ? 1 : 0))
        ]);
  }

  /// A free NPC takes [id]'s place in the current fight.
  static TournamentState? replace(TournamentState s, String id) {
    final b = s.bracket;
    if (b == null || s.phase != TourneyPhase.running) return null;
    for (final n in kDuelNpcs) {
      final next = b.replace(id, n.id);
      if (next != null) return s.copyWith(bracket: next);
    }
    return null;
  }

  static int gold(TourneyEntrant e, {required bool champion}) =>
      (e.fought ? goldEntry : 0) +
      e.wins * goldWin +
      (champion ? goldChampion : 0);

  /// The champion is known: renown, prizes and the wait.
  static TownState finish(TownState t, [RenownConfig? cfg]) {
    final s = t.tournament;
    final d = def(cfg);
    final champion = s?.bracket?.champion;
    if (s == null ||
        d == null ||
        champion == null ||
        s.phase != TourneyPhase.running) {
      return t;
    }
    return t.copyWith(
      tournament: () =>
          s.copyWith(phase: TourneyPhase.cooldown, endDay: t.sky.day),
      renown: RenownRules.held(t.renown, d.id, t.sky.day,
          won: s.entrants.any((e) => e.fought)),
      tourneyPrizes: [
        ...t.tourneyPrizes,
        for (final e in s.entrants)
          if (gold(e, champion: s.placeOf(e) == champion) case final g
              when g > 0 &&
                  e.key.isNotEmpty &&
                  !t.tourneyPrizes.any((p) => p.id == s.id && p.key == e.key))
            TourneyPrize(
                id: s.id,
                key: e.key,
                gold: g,
                champion: s.placeOf(e) == champion),
      ],
    );
  }

  /// No prizes or renown, and the wait starts. `null` if there is
  /// nothing to cancel.
  static TownState? cancel(TownState t, [RenownConfig? cfg]) {
    final s = t.tournament;
    final d = def(cfg);
    if (s == null || d == null || s.phase == TourneyPhase.cooldown) return null;
    return t.copyWith(
      tournament: () => null,
      renown: RenownRules.held(t.renown, d.id, t.sky.day, won: false),
    );
  }
}
