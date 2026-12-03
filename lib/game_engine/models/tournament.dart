import '../rules/bracket_rules.dart';
import 'duel_key.dart';

/// Where a tournament is (docs/specs/tournament.md § 2). `locked` is not
/// having a [TournamentState] and not waiting for the next one.
enum TourneyPhase { signup, ready, running, cooldown }

/// A character signed up. Everything but [key] is public.
class TourneyEntrant {
  const TourneyEntrant({
    required this.id,
    required this.name,
    required this.classId,
    this.key = '',
    this.fought = false,
    this.wins = 0,
    this.out = false,
    this.playerId,
    this.ready = false,
    this.team = '',
  });

  /// The captain it fights with (§ 14): its entrant id. Empty for a
  /// captain or in 1 vs 1. In a free fight, [sideB] or empty (side A).
  final String team;
  static const sideB = 'b';

  /// Number in this tournament: `h1`, `h2`...
  final String id;
  final String name, classId;

  /// Its `DuelKey`: only on the host and in its save. Empty on clients.
  final String key;

  /// Chose an action in at least one duel.
  final bool fought;

  /// Wins in duels it played (§ 8).
  final int wins;

  /// Gave up the tournament: loses its next fight.
  final bool out;

  /// Its connection now, and whether it is ready to fight. Not saved.
  final String? playerId;
  final bool ready;

  TourneyEntrant copyWith({
    bool? fought,
    int? wins,
    bool? out,
    String? Function()? playerId,
    bool? ready,
    String? team,
  }) =>
      TourneyEntrant(
        id: id,
        name: name,
        classId: classId,
        key: key,
        fought: fought ?? this.fought,
        wins: wins ?? this.wins,
        out: out ?? this.out,
        playerId: playerId == null ? this.playerId : playerId(),
        ready: ready ?? this.ready,
        team: team ?? this.team,
      );

  Map<String, Object?> toJson({required bool public}) => {
        'i': id,
        'n': name,
        'c': classId,
        if (!public) 'k': key,
        if (fought) 'f': 1,
        if (wins > 0) 'w': wins,
        if (out) 'o': 1,
        if (public && playerId != null) 'p': playerId,
        if (public && ready) 'r': 1,
        if (team.isNotEmpty) 'tm': team,
      };

  static final _id = RegExp(r'^h[1-9]\d*$');
  static bool isId(String id) => _id.hasMatch(id);

  static TourneyEntrant? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final (id, name, cls) = (raw['i'], raw['n'], raw['c']);
    final (wins, key, pid) = (raw['w'] ?? 0, raw['k'], raw['p']);
    final team = raw['tm'] ?? '';
    if (id is! String ||
        !isId(id) ||
        name is! String ||
        cls is! String ||
        wins is! int ||
        wins < 0 ||
        team is! String ||
        (team.isNotEmpty && team != sideB && (!isId(team) || team == id)) ||
        (key != null && DuelKey.parse(key) == null)) {
      return null;
    }
    return TourneyEntrant(
      id: id,
      name: name,
      classId: cls,
      key: key is String ? key : '',
      fought: raw['f'] == 1,
      wins: wins,
      out: raw['o'] == 1,
      playerId: pid is String ? pid : null,
      ready: raw['r'] == 1,
      team: team,
    );
  }
}

/// A tournament of the world: the real one or the test one. Immutable.
class TournamentState {
  const TournamentState({
    required this.id,
    required this.phase,
    this.openDay = 0,
    this.endDay = 0,
    this.entrants = const [],
    this.next = 1,
    this.seed = 0,
    this.bracket,
    this.callLeft,
    this.callOn = false,
    this.live = false,
    this.size = 1,
    this.sizeB = 0,
  });

  /// Free sides (§ 14): fighters of side B; [size] is side A. `0` = a
  /// bracket. One single fight, test tournament only, no prizes.
  final int sizeB;
  bool get free => sizeB > 0;

  /// Fighters per side (§ 14): 1, 2 or 3.
  final int size;
  static const maxSize = 3;

  /// [captain] and the entrants signed up in its team.
  List<TourneyEntrant> team(String captain) => [
        for (final e in entrants)
          if (e.id == captain || e.team == captain) e
      ];

  /// The bracket place [e] fights for: its captain, or itself.
  String placeOf(TourneyEntrant e) => e.team.isEmpty ? e.id : e.team;

  /// 128 random bits: prizes are paid once per id.
  final String id;
  final TourneyPhase phase;

  /// First day it can start, and the day it ended.
  final int openDay, endDay;

  /// In sign-up order: the first `Bracket.size` play, the rest wait.
  final List<TourneyEntrant> entrants;

  /// Number of the next entrant.
  final int next;

  /// Only on the host and in its save.
  final int seed;
  final Bracket? bracket;

  /// Seconds left of the call when [callOn] last changed (§ 4). Not
  /// saved; clients count down on their own.
  final int? callLeft;
  final bool callOn;

  /// The current fight is in the arena now: anyone can go and watch.
  /// Not saved.
  final bool live;

  /// The fight being played, as the arena knows it.
  String? get fight {
    if (free) return phase == TourneyPhase.running ? '$id:free' : null;
    final f = bracket?.current;
    return phase != TourneyPhase.running || f == null ? null : '$id:$f';
  }

  TourneyEntrant? entrant(String? id) {
    for (final e in entrants) {
      if (e.id == id) return e;
    }
    return null;
  }

  TourneyEntrant? byKey(String? key) {
    if (key == null || key.isEmpty) return null;
    for (final e in entrants) {
      if (e.key == key) return e;
    }
    return null;
  }

  /// The entrant [playerId] plays now (also on clients).
  TourneyEntrant? byPlayer(String playerId) {
    for (final e in entrants) {
      if (e.playerId == playerId) return e;
    }
    return null;
  }

  TournamentState copyWith({
    TourneyPhase? phase,
    int? endDay,
    List<TourneyEntrant>? entrants,
    int? next,
    int? seed,
    Bracket? bracket,
    int? Function()? callLeft,
    bool? callOn,
    bool? live,
    int? size,
    int? sizeB,
  }) =>
      TournamentState(
        id: id,
        phase: phase ?? this.phase,
        openDay: openDay,
        endDay: endDay ?? this.endDay,
        entrants:
            entrants == null ? this.entrants : List.unmodifiable(entrants),
        next: next ?? this.next,
        seed: seed ?? this.seed,
        bracket: bracket ?? this.bracket,
        callLeft: callLeft == null ? this.callLeft : callLeft(),
        callOn: callOn ?? this.callOn,
        live: live ?? this.live,
        size: size ?? this.size,
        sizeB: sizeB ?? this.sizeB,
      );

  /// [entrant] changed, by its id.
  TournamentState withEntrant(TourneyEntrant entrant) => copyWith(entrants: [
        for (final e in entrants) e.id == entrant.id ? entrant : e
      ]);

  /// [public]: what every client gets, without keys or the seed.
  Map<String, Object?> toJson({required bool public}) => {
        'id': id,
        'ph': phase.name,
        if (openDay != 0) 'd': openDay,
        if (endDay != 0) 'e': endDay,
        'n': next,
        if (entrants.isNotEmpty)
          'h': [for (final e in entrants) e.toJson(public: public)],
        if (!public) 's': seed,
        if (bracket != null) 'b': bracket!.toJson(),
        if (public && callLeft != null) 'cl': callLeft,
        if (public && callOn) 'co': 1,
        if (public && live) 'lv': 1,
        if (size != 1) 'sz': size,
        if (sizeB != 0) 'zb': sizeB,
      };

  /// `null` if anything doesn't fit: the world loads without it.
  static TournamentState? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = DuelKey.parse(raw['id']);
    final phase =
        TourneyPhase.values.where((p) => p.name == raw['ph']).firstOrNull;
    final list = raw['h'] ?? const [];
    final (open, end) = (raw['d'] ?? 0, raw['e'] ?? 0);
    final (next, seed, left) = (raw['n'] ?? 1, raw['s'] ?? 0, raw['cl']);
    final size = raw['sz'] ?? 1;
    final sizeB = raw['zb'] ?? 0;
    if (id == null ||
        phase == null ||
        list is! List ||
        open is! int ||
        end is! int ||
        next is! int ||
        seed is! int ||
        size is! int ||
        size < 1 ||
        size > maxSize ||
        sizeB is! int ||
        sizeB < 0 ||
        sizeB > maxSize) {
      return null;
    }
    final entrants = <TourneyEntrant>[];
    for (final x in list) {
      final e = TourneyEntrant.fromJson(x);
      if (e == null ||
          entrants.any(
              (o) => o.id == e.id || (e.key.isNotEmpty && o.key == e.key)) ||
          int.parse(e.id.substring(1)) >= next) {
        return null;
      }
      entrants.add(e);
    }
    Bracket? bracket;
    if (raw['b'] != null) {
      bracket = Bracket.fromJson(raw['b']);
      if (bracket == null) return null;
      final ids = {for (final e in entrants) e.id};
      if (bracket.places.any((p) => TourneyEntrant.isId(p) && !ids.contains(p)) ||
          bracket.seats.values.any(TourneyEntrant.isId)) {
        return null;
      }
    }
    if ((sizeB == 0 &&
            ((phase == TourneyPhase.running && bracket?.current == null) ||
                (phase == TourneyPhase.running) !=
                    (bracket != null && phase != TourneyPhase.cooldown))) ||
        (sizeB > 0 && bracket != null) ||
        (phase == TourneyPhase.ready && entrants.isEmpty && open > 0)) {
      return null;
    }
    return TournamentState(
      id: id,
      phase: phase,
      openDay: open,
      endDay: end,
      entrants: List.unmodifiable(entrants),
      next: next,
      seed: seed,
      bracket: bracket,
      callLeft: left is int ? left : null,
      callOn: raw['co'] == 1,
      live: raw['lv'] == 1,
      size: size,
      sizeB: sizeB,
    );
  }
}

/// A prize waiting for its owner to confirm it was saved (§ 8).
class TourneyPrize {
  const TourneyPrize({
    required this.id,
    required this.gold,
    this.champion = false,
    this.key = '',
    this.playerId,
  });

  /// The tournament.
  final String id;
  final int gold;
  final bool champion;

  /// Only on the host and in its save.
  final String key;

  /// Its owner's connection now. Not saved.
  final String? playerId;

  TourneyPrize at(String? playerId) => TourneyPrize(
      id: id, gold: gold, champion: champion, key: key, playerId: playerId);

  Map<String, Object?> toJson({required bool public}) => {
        'id': id,
        'g': gold,
        if (champion) 'c': 1,
        if (!public) 'k': key,
        if (public) 'p': playerId,
      };

  static TourneyPrize? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = DuelKey.parse(raw['id']);
    final (gold, key, pid) = (raw['g'], DuelKey.parse(raw['k']), raw['p']);
    if (id == null || gold is! int || gold < 0) return null;
    if (key == null && pid is! String) return null;
    return TourneyPrize(
      id: id,
      gold: gold,
      champion: raw['c'] == 1,
      key: key ?? '',
      playerId: pid is String ? pid : null,
    );
  }
}
