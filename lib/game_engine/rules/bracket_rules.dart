import 'mulberry32.dart';

/// The Coliseum bracket (docs/specs/tournament.md § 4): 8 places and 7
/// fights, 0–3 the first round, 4–5 the semifinals and 6 the final. Pure
/// and immutable. Entrants are opaque ids.
class Bracket {
  const Bracket._(this.places, this.seats, this.winners);

  static const size = 8;
  static const fights = 7;

  /// The drawn order.
  final List<String> places;

  /// Who takes over a side from a fight on: (fight, side) → entrant.
  final Map<(int, int), String> seats;

  /// The winner of each finished fight, in order.
  final List<String> winners;

  /// Draws every place from [seed]. [entrants] (1 to 8, in sign-up order)
  /// plus as many of [npcs] as needed. `null` if it can't be filled.
  static Bracket? draw(List<String> entrants, List<String> npcs, int seed) {
    final free = [
      for (final n in npcs)
        if (!entrants.contains(n)) n
    ];
    if (entrants.isEmpty ||
        entrants.length > size ||
        entrants.toSet().length != entrants.length ||
        free.toSet().length != free.length ||
        entrants.length + free.length < size) {
      return null;
    }
    final r = mulberry32(seed);
    void shuffle(List<String> l) {
      for (var i = l.length - 1; i > 0; i--) {
        final j = (r() * (i + 1)).floor();
        final t = l[i];
        l[i] = l[j];
        l[j] = t;
      }
    }

    shuffle(free);
    final all = [...entrants, ...free.take(size - entrants.length)];
    shuffle(all);
    return Bracket._(List.unmodifiable(all), const {}, const []);
  }

  /// The fight to play now, or `null` when there is a champion.
  int? get current => winners.length < fights ? winners.length : null;

  String? get champion => current == null ? winners.last : null;

  /// Both sides of [fight]; `null` while one is still unknown.
  (String, String)? pair(int fight) {
    if (fight < 0 || fight >= fights) return null;
    final a = _side(fight, 0), b = _side(fight, 1);
    return a == null || b == null ? null : (a, b);
  }

  /// Who is on [side] (0 or 1) of [fight]; `null` while unknown.
  String? sideOf(int fight, int side) =>
      fight < 0 || fight >= fights ? null : _side(fight, side);

  String? _side(int fight, int side) {
    final seat = seats[(fight, side)];
    if (seat != null) return seat;
    if (fight < 4) return places[fight * 2 + side];
    final from = (fight - 4) * 2 + side;
    return from < winners.length ? winners[from] : null;
  }

  /// Saves the result of [fight], once. `null` if it isn't the current
  /// one or [winner] isn't in it.
  Bracket? result(int fight, String winner) {
    final p = pair(fight);
    if (fight != current || p == null || (winner != p.$1 && winner != p.$2)) {
      return null;
    }
    return Bracket._(places, seats, List.unmodifiable([...winners, winner]));
  }

  /// [npc] takes the place of [gone] from the current fight on: [gone]
  /// keeps its earlier wins and never comes back. `null` if [gone] isn't
  /// in that fight or [npc] was already in the bracket.
  Bracket? replace(String gone, String npc) {
    final fight = current;
    final p = fight == null ? null : pair(fight);
    if (p == null ||
        (gone != p.$1 && gone != p.$2) ||
        places.contains(npc) ||
        seats.containsValue(npc)) {
      return null;
    }
    return Bracket._(
        places,
        Map.unmodifiable({...seats, (fight!, gone == p.$1 ? 0 : 1): npc}),
        winners);
  }

  Map<String, Object> toJson() => {
        'p': places,
        if (seats.isNotEmpty)
          's': [
            for (final e in seats.entries) [e.key.$1, e.key.$2, e.value]
          ],
        if (winners.isNotEmpty) 'w': winners,
      };

  /// Replays everything: `null` if anything doesn't fit.
  static Bracket? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final p = raw['p'], s = raw['s'] ?? const [], w = raw['w'] ?? const [];
    if (p is! List || s is! List || w is! List) return null;
    if (p.length != size ||
        w.length > fights ||
        [...p, ...w].any((x) => x is! String) ||
        p.toSet().length != size) {
      return null;
    }
    final swaps = <(int, int), String>{};
    for (final x in s) {
      if (x is! List || x.length != 3) return null;
      final (f, side, id) = (x[0], x[1], x[2]);
      if (f is! int || side is! int || id is! String) return null;
      if (swaps.containsKey((f, side))) return null;
      swaps[(f, side)] = id;
    }
    Bracket? b = Bracket._(List.unmodifiable(p.cast<String>()), const {}, const []);
    var used = 0;
    for (var f = 0; f <= w.length && f < fights; f++) {
      for (var side = 0; side < 2; side++) {
        final npc = swaps[(f, side)];
        if (npc == null) continue;
        final pair = b!.pair(f);
        if (pair == null) return null;
        b = b.replace(side == 0 ? pair.$1 : pair.$2, npc);
        if (b == null) return null;
        used++;
      }
      if (f < w.length) {
        b = b!.result(f, w[f] as String);
        if (b == null) return null;
      }
    }
    return used == swaps.length ? b : null;
  }
}
