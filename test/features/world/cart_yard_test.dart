import 'package:echos_del_tiempo/features/world/presentation/map/cart_yard.dart';
import 'package:echos_del_tiempo/game_engine/models/mine_state.dart';
import 'package:flutter_test/flutter_test.dart';

// The traffic of the town cart station (mining_smithing.md § 1.8).

const _travel = 90.0;

List<(String, MineCart)> _parked(int n) => [
      for (var i = 0; i < n; i++)
        ('c$i', MineCart(phase: CartPhase.town, t: i.toDouble())),
    ];

/// Runs [yard] from [from] to [to] checking that no two carts touch and
/// that nothing leaves the station.
List<YardCart> _run(CartYard yard, List<(String, MineCart)> carts, double from,
    double to) {
  var out = const <YardCart>[];
  for (var now = from; now <= to; now += 0.05) {
    out = yard.update(carts, now, _travel);
    expect(out.where((k) => k.full).length,
        lessThanOrEqualTo(CartYard.bays));
    for (final a in out) {
      expect(a.y, inInclusiveRange(0, 48 - CartYard.cartH));
      expect(a.x, inInclusiveRange(-CartYard.cartW, 64));
      for (final b in out) {
        if (a.place == b.place) continue;
        final apart = (a.x - b.x).abs() >= CartYard.cartW ||
            (a.y - b.y).abs() >= CartYard.cartH;
        expect(apart, isTrue, reason: '$now: $a $b');
      }
    }
  }
  return out;
}

void main() {
  for (var n = 0; n <= 7; n++) {
    test('$n parked carts: up to 4 in line, the rest wait', () {
      final yard = CartYard();
      final out = yard.update(_parked(n), 100, _travel);
      final shown = n < 4 ? n : 4;
      expect({for (final k in out) k.bay}, {for (var i = 0; i < shown; i++) i});
      expect({for (final k in out) k.place},
          {for (var i = 0; i < shown; i++) 'c$i'});
      expect(yard.waiting, n - shown);
    });
  }

  test('one that arrives comes up the hole and goes to the front', () {
    final yard = CartYard();
    final carts = [('a', const MineCart(phase: CartPhase.toTown, t: 100))];
    expect(yard.update(carts, 101, _travel), isEmpty);
    yard.update(carts, 187, _travel);
    final out = _run(yard, carts, 187.05, 189);
    expect(out.single.bay, isNull, reason: 'still rolling in');
    expect(out.single.full, isTrue);
    expect(
        _run(
                yard,
                [('a', const MineCart(phase: CartPhase.town, t: 190))],
                189.05,
                192)
            .single
            .bay,
        0);
  });

  test('several at once come in one by one, in order', () {
    final yard = CartYard();
    yard.update(const [], 99.9, _travel);
    final out = _run(yard, _parked(6), 100, 115);
    expect([for (final k in out) (k.place, k.bay)],
        [('c0', 0), ('c1', 1), ('c2', 2), ('c3', 3)]);
    expect(yard.waiting, 2);
  });

  test('nothing moves until the front one is emptied; then one by one', () {
    final yard = CartYard();
    final start = yard.update(_parked(6), 100, _travel);
    expect(_run(yard, _parked(6), 100.05, 130), start);
    final carts = [
      for (final (place, c) in _parked(6))
        place == 'c0' ? (place, const MineCart(phase: CartPhase.back, t: 130)) : (place, c),
    ];
    // The next one waits for the front to be free.
    var now = 130.0;
    double front() {
      now += 0.05;
      final out = {for (final k in yard.update(carts, now, _travel)) k.place: k};
      expect(out['c1']!.y == 2 || out['c0']!.y >= 34, isTrue);
      expect(out['c2']!.x == 33 || out['c1']!.y >= 18, isTrue);
      return out['c0']?.x ?? -99;
    }

    while (front() > 20) {}
    final out = _run(yard, carts, now + 0.05, now + 10);
    expect({for (final k in out) k.place: k.bay},
        {'c1': 0, 'c2': 1, 'c3': 2, 'c4': 3});
    expect(yard.waiting, 1);
    expect(out.every((k) => k.full), isTrue);
  });

  test('several emptied at once leave one behind the other', () {
    final yard = CartYard();
    yard.update(_parked(6), 100, _travel);
    final carts = [
      for (final (place, c) in _parked(6))
        place == 'c0' || place == 'c1'
            ? (place, const MineCart(phase: CartPhase.back, t: 100))
            : (place, c),
    ];
    final out = _run(yard, carts, 100.05, 120);
    expect({for (final k in out) k.place: k.bay},
        {'c2': 0, 'c3': 1, 'c4': 2, 'c5': 3});
    expect(yard.waiting, 0);
  });

  test('the line follows who gets to town first, not who left first', () {
    final yard = CartYard();
    yard.update(const [], 189, _travel);
    final carts = [
      ('late', const MineCart(phase: CartPhase.toTown, t: 101)),
      ('here', const MineCart(phase: CartPhase.town, t: 189)),
    ];
    final out = _run(yard, carts, 189.05, 196);
    expect([for (final k in out) (k.place, k.bay)],
        [('here', 0), ('late', 1)]);
  });

  test('a cart already back at its mine still rolls out', () {
    final yard = CartYard();
    yard.update(_parked(1), 100, _travel);
    expect(yard.update(const [], 100.1, _travel).single.full, isFalse);
    expect(_run(yard, const [], 100.15, 104), isEmpty);
  });

  test('coming back to town shows them in place, nothing moving', () {
    final yard = CartYard();
    yard.update(_parked(1), 100, _travel);
    final out = yard.update(_parked(4), 160, _travel);
    expect(out.map((k) => k.bay), [0, 1, 2, 3]);
  });
}
