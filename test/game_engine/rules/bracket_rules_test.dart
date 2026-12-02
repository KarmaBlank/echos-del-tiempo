import 'dart:convert';

import 'package:echos_del_tiempo/game_engine/rules/bracket_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Coliseum bracket (docs/specs/tournament.md § 4 and § 12).
void main() {
  final npcs = [for (var i = 0; i < 10; i++) 'n$i'];
  List<String> people(int n) => [for (var i = 0; i < n; i++) 'p$i'];

  test('1 to 8 entrants always fill 8 places; same seed, same draw', () {
    for (var n = 1; n <= 8; n++) {
      final b = Bracket.draw(people(n), npcs, 77)!;
      expect(b.places.toSet().length, 8);
      expect(b.places, containsAll(people(n)));
      expect(Bracket.draw(people(n), npcs, 77)!.places, b.places);
    }
    expect(Bracket.draw(people(0), npcs, 1), isNull);
    expect(Bracket.draw(people(9), npcs, 1), isNull);
    expect(Bracket.draw(['a', 'a'], npcs, 1), isNull);
    expect(Bracket.draw(people(1), npcs.take(6).toList(), 1), isNull);
  });

  test('every place can be anyone\'s', () {
    final at = <int>{};
    for (var seed = 0; seed < 200; seed++) {
      at.add(Bracket.draw(people(4), npcs, seed)!.places.indexOf('p0'));
    }
    expect(at.length, 8);
  });

  test('7 fights in order, each saved once, and a champion', () {
    var b = Bracket.draw(people(5), npcs, 3)!;
    expect((b.pair(4), b.pair(6), b.pair(7), b.pair(-1)),
        (null, null, null, null));
    for (var f = 0; f < Bracket.fights; f++) {
      expect((b.current, b.champion), (f, null));
      final (x, y) = b.pair(f)!;
      expect(b.result(f, 'nobody'), isNull);
      expect(b.result(f + 1, x), isNull);
      final next = b.result(f, f.isEven ? x : y)!;
      expect(next.result(f, y), isNull);
      b = next;
    }
    expect((b.current, b.champion), (null, b.winners.last));
    expect(b.pair(6), (b.winners[4], b.winners[5]));
    expect(b.replace(b.champion!, 'late'), isNull);
  });

  test('an absent one is replaced from that fight on, keeping its wins', () {
    var b = Bracket.draw(people(8), const [], 9)!;
    final first = b.places.first;
    for (var f = 0; f < 4; f++) {
      b = b.result(f, b.pair(f)!.$1)!;
    }
    expect(b.replace('nobody', 'n0'), isNull);
    expect(b.replace(first, b.places.last), isNull);
    // Both are missing.
    final (x, y) = b.pair(4)!;
    expect(x, first);
    b = b.replace(x, 'n0')!.replace(y, 'n1')!;
    expect(b.pair(4), ('n0', 'n1'));
    expect(b.winners.first, first);
    expect(b.replace('n0', 'n1'), isNull);
    expect(b.result(4, first), isNull);
    expect(b.result(4, 'n1')!.result(5, b.pair(5)!.$1)!.pair(6)!.$1, 'n1');
  });

  test('saved and loaded at every point; damaged data is dropped', () {
    var b = Bracket.draw(people(3), npcs, 5)!;
    void check() {
      final json = jsonEncode(b.toJson());
      expect(jsonEncode(Bracket.fromJson(jsonDecode(json))!.toJson()), json);
    }

    var extra = 0;
    while (b.current != null) {
      check();
      b = b.replace(b.pair(b.current!)!.$2, 'x${extra++}')!;
      check();
      b = b.result(b.current!, b.pair(b.current!)!.$2)!;
    }
    check();
    final good = b.toJson();
    for (final bad in <Object?>[
      null,
      3,
      {},
      {...good, 'p': ['a']},
      {...good, 'p': List.filled(8, 'a')},
      {...good, 'w': ['nobody']},
      {...good, 'w': [1]},
      {...good, 's': [[9, 0, 'z']]},
      {...good, 's': [[0, 5, 'z']]},
      {...good, 's': ['z']},
    ]) {
      expect(Bracket.fromJson(bad), isNull, reason: '$bad');
    }
  });
}
