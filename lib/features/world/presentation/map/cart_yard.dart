import 'dart:math' as math;

import '../../../../game_engine/models/mine_state.dart';

/// Where one cart is in the station, in px from its top left corner.
typedef YardCart = ({String place, double x, double y, bool full, int? bay});

class _Tracked {
  _Tracked(this.s, this.slot);

  /// Px rolled along the track since the mouth.
  double s;

  /// Its place in the line (0 = the front), or the one it rolls to.
  int slot;
  bool leaving = false;
}

/// Traffic of the 4 × 3 town cart station (mining_smithing.md § 1.8): one
/// U-shaped track. Carts come up from the top hole and queue; the front
/// one stays at the end of the U until it is emptied, then goes down the
/// bottom hole, and only then does the next one move up. The rest wait
/// underground. Only the view; the rules live in `MineWorkRules`.
class CartYard {
  /// Carts that fit in the line.
  static const bays = 4;

  /// Size of a drawn cart, wheels included.
  static const cartW = 14.0, cartH = 12.0;

  /// Px per second.
  static const speed = 36.0;

  /// The view was elsewhere (or just opened) after this long: whatever is
  /// parked shows already in place.
  static const _away = 1.5;

  static const _fromX = -cartW, _turnX = 49.0;
  static const _inY = 2.0, _frontY = 18.0, _outY = 34.0, _gap = 16.0;

  // Along the track: the turn, the front, the bottom turn, the end.
  static const _turn = _turnX - _fromX;
  static const _front = _turn + _frontY - _inY;
  static const _bottom = _turn + _outY - _inY;
  static const _end = _bottom + _turn;

  static double _slotS(int slot) => _front - slot * _gap;

  final _line = <String, _Tracked>{};
  double? _last;

  /// Carts parked in town that do not fit in the line yet.
  int waiting = 0;

  /// Seconds to roll in to [slot], and to leave from the front.
  static double enterSec(int slot) => _slotS(slot) / speed;
  static const leaveSec = (_end - _front) / speed;

  /// Moves the traffic to world time [now]. [carts] are the ones away
  /// from their mine (`MineWorkRules.townCarts`); [travel] is how long
  /// one takes to get to town.
  List<YardCart> update(
      List<(String, MineCart)> carts, double now, double travel) {
    final last = _last;
    final fresh = last == null || now < last || now - last > _away;
    _last = now;
    if (fresh) _line.clear();
    final by = {for (final (p, c) in carts) p: c};

    // In the order they get to town, the order they are emptied.
    double at(MineCart c) => c.phase == CartPhase.toTown ? c.t + travel : c.t;
    final coming = [
      for (final e in carts)
        if (e.$2.phase == CartPhase.town || e.$2.phase == CartPhase.toTown) e,
    ];
    final order = {for (final (i, e) in coming.indexed) e.$1: i};
    coming.sort((a, b) {
      final c = at(a.$2).compareTo(at(b.$2));
      return c != 0 ? c : order[a.$1]!.compareTo(order[b.$1]!);
    });

    if (fresh) {
      for (final (place, c) in coming) {
        if (c.phase != CartPhase.town || _line.length >= bays) continue;
        _line[place] = _Tracked(_slotS(_line.length), _line.length);
      }
    } else {
      // Small steps: each cart only moves once its way is clear.
      var left = now - last;
      do {
        final dt = math.min(left, 1 / 60);
        _step(dt, by, coming, now, travel);
        left -= dt;
      } while (left > 1e-9);
    }
    waiting = 0;
    for (final (place, c) in coming) {
      if (c.phase == CartPhase.town && !_line.containsKey(place)) waiting++;
    }

    return [
      for (final MapEntry(:key, value: t) in _line.entries)
        _place(key, t, by[key]),
    ];
  }

  void _step(double dt, Map<String, MineCart> by,
      List<(String, MineCart)> coming, double now, double travel) {
    for (final t in _line.values) {
      t.s = t.leaving
          ? t.s + speed * dt
          : math.min(_slotS(t.slot), t.s + speed * dt);
    }
    _line.removeWhere((_, t) => t.leaving && t.s >= _end);

    double out = double.infinity;
    _Tracked? ahead;
    for (final MapEntry(:key, value: t) in _line.entries) {
      if (t.leaving) {
        out = math.min(out, t.s);
        continue;
      }
      final still = t.s >= _slotS(t.slot);
      if (still && t.slot == 0) {
        final phase = by[key]?.phase;
        if (phase != CartPhase.town &&
            phase != CartPhase.toTown &&
            out >= _bottom + cartW) {
          t.leaving = true;
          out = t.s;
          continue;
        }
      } else if (still) {
        final clear = ahead == null
            ? t.slot > 1 || out >= _bottom
            : ahead.slot < t.slot - 1 && ahead.s >= _slotS(ahead.slot);
        if (clear) t.slot--;
      }
      ahead = t;
    }

    // One more comes up, if the end of the line is free.
    if (ahead != null &&
        (ahead.slot >= bays - 1 || ahead.s < _slotS(ahead.slot))) {
      return;
    }
    final n = _line.values.where((t) => !t.leaving).length;
    for (final (place, c) in coming) {
      if (_line.containsKey(place)) continue;
      if (c.phase == CartPhase.town || c.t + travel - now <= enterSec(n)) {
        _line[place] = _Tracked(0, bays - 1);
      }
      return;
    }
  }

  YardCart _place(String place, _Tracked t, MineCart? cart) {
    final phase = cart?.phase;
    final full = !t.leaving &&
        (phase == CartPhase.town || phase == CartPhase.toTown);
    final (x, y) = t.s <= _turn
        ? (_fromX + t.s, _inY)
        : t.s <= _bottom
            ? (_turnX, _inY + t.s - _turn)
            : (_turnX - (t.s - _bottom), _outY);
    final parked = !t.leaving && t.s >= _slotS(t.slot);
    return (
      place: place,
      x: x,
      y: y,
      full: full,
      bay: parked ? t.slot : null
    );
  }
}
