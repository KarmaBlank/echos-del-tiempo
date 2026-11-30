import 'dart:math' as math;

import '../../../../game_engine/models/mine_state.dart';

/// Where one cart is in the station, in px from its top left corner.
typedef YardCart = ({String place, double x, double y, bool full, int? bay});

enum _Move { enter, parked, leaving }

class _Tracked {
  _Tracked(this.bay, this.move, this.start);
  final int bay;
  _Move move;
  double start;
}

/// Traffic of the 4 × 3 town cart station (mining_smithing.md § 1.8):
/// carts come in along the top track into one of 4 bays, keep it, and
/// leave along the bottom track; one cart moves on each track at a time
/// and the rest wait underground. Only the view; the rules live in
/// `MineWorkRules`.
class CartYard {
  static const bays = 4;

  /// Size of a drawn cart, wheels included.
  static const cartW = 14.0, cartH = 12.0;

  /// Px per second.
  static const speed = 36.0;

  /// The view was elsewhere (or just opened) after this long: whatever is
  /// parked shows already in place.
  static const _away = 1.5;

  static const _tile = 16.0;
  static const _inY = 2.0, _bayY = 18.0, _outY = 34.0;
  static const _fromX = -cartW, _toX = _tile * bays;

  final _carts = <String, _Tracked>{};
  double? _last;

  /// Carts parked in town with no bay yet.
  int waiting = 0;

  static double _bayX(int bay) => bay * _tile + 1;

  /// Seconds to come in to [bay], and to leave from it.
  static double enterSec(int bay) =>
      (_bayX(bay) - _fromX + _bayY - _inY) / speed;
  static double leaveSec(int bay) =>
      (_toX - _bayX(bay) + _outY - _bayY) / speed;

  /// Moves the traffic to world time [now]. [carts] are the ones away
  /// from their mine, oldest first (`MineWorkRules.townCarts`); [travel]
  /// is how long one takes to get to town.
  List<YardCart> update(
      List<(String, MineCart)> carts, double now, double travel) {
    final last = _last;
    final fresh = last == null || now < last || now - last > _away;
    _last = now;
    if (fresh) _carts.clear();
    final by = {for (final (p, c) in carts) p: c};

    _carts.removeWhere((_, t) =>
        t.move == _Move.leaving && now - t.start >= leaveSec(t.bay));
    for (final t in _carts.values) {
      if (t.move == _Move.enter && now - t.start >= enterSec(t.bay)) {
        t.move = _Move.parked;
      }
    }

    // Out: emptied carts, one at a time.
    bool busy(_Move m) => _carts.values.any((t) => t.move == m);
    if (!busy(_Move.leaving)) {
      for (final MapEntry(:key, value: t) in _carts.entries) {
        final phase = by[key]?.phase;
        if (t.move != _Move.parked ||
            phase == CartPhase.town ||
            phase == CartPhase.toTown) {
          continue;
        }
        t
          ..move = _Move.leaving
          ..start = now;
        break;
      }
    }

    // In: in the order they arrive, while there is a free bay.
    waiting = 0;
    for (final (place, c) in carts) {
      if (_carts.containsKey(place)) continue;
      final here = c.phase == CartPhase.town;
      final used = {for (final t in _carts.values) t.bay};
      final free = [
        for (var i = 0; i < bays; i++)
          if (!used.contains(i)) i,
      ].firstOrNull;
      final soon = c.phase == CartPhase.toTown &&
          c.t + travel - now <= enterSec(free ?? bays - 1);
      if (!here && !soon) continue;
      if (free != null && (fresh && here)) {
        _carts[place] = _Tracked(free, _Move.parked, now);
      } else if (free != null && waiting == 0 && !busy(_Move.enter)) {
        _carts[place] = _Tracked(free, _Move.enter, now);
      } else if (here) {
        waiting++;
      }
    }

    return [
      for (final MapEntry(:key, value: t) in _carts.entries)
        _place(key, t, now, by[key]),
    ];
  }

  YardCart _place(String place, _Tracked t, double now, MineCart? cart) {
    final bx = _bayX(t.bay);
    final gone = math.max(0.0, now - t.start) * speed;
    final phase = cart?.phase;
    final full = t.move != _Move.leaving &&
        (phase == CartPhase.town || phase == CartPhase.toTown);
    switch (t.move) {
      case _Move.parked:
        return (place: place, x: bx, y: _bayY, full: full, bay: t.bay);
      case _Move.enter:
        // Along the track, then down into the bay.
        final side = bx - _fromX;
        return gone < side
            ? (place: place, x: _fromX + gone, y: _inY, full: full, bay: null)
            : (
                place: place,
                x: bx,
                y: math.min(_bayY, _inY + gone - side),
                full: full,
                bay: null
              );
      case _Move.leaving:
        const down = _outY - _bayY;
        return gone < down
            ? (place: place, x: bx, y: _bayY + gone, full: full, bay: null)
            : (
                place: place,
                x: math.min(_toX, bx + gone - down),
                y: _outY,
                full: full,
                bay: null
              );
    }
  }
}
