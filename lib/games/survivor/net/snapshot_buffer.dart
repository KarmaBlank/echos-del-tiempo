import 'dart:math' as math;

import '../engine/survivor_view.dart';

/// Client-side playback of the host's snapshots (§ 13.19).
///
/// Snapshots arrive about every 66 ms, some late, some lost, some out of
/// order. Drawing each one as it lands makes everything move in steps.
/// Instead the client draws [delayMs] in the past: there are almost
/// always two snapshots around that moment, and foes, weapons and the
/// other heroes glide between them. Pick offers, life and the rest of
/// the run state come from the newest snapshot, so menus don't lag.
class SnapshotBuffer {
  SnapshotBuffer({this.delayMs = 150});

  /// How far behind the newest snapshot the client draws. Two snapshot
  /// gaps: one lost snapshot still leaves something to glide toward.
  final double delayMs;

  final _snaps = <_Snap>[];
  double? _renderAt;
  double _sinceNewest = 0;
  int _seenMarks = 0;
  double _floor = -1;

  /// Newest snapshot received (the run state the menus read).
  SurvivorView? get newest => _snaps.isEmpty ? null : _snaps.last.v;

  /// Where the host had hero [id] in the newest snapshot.
  (double, double)? hostHero(String id) =>
      _snaps.isEmpty ? null : _snaps.last.heroes[id];

  int get length => _snaps.length;

  /// Forgets everything (a new run began). Snapshots older than the
  /// last one seen are still refused: the lossy lane may deliver a late
  /// one of the run that just ended.
  void reset() {
    if (_snaps.isNotEmpty) _floor = math.max(_floor, _snaps.last.q);
    _snaps.clear();
    _renderAt = null;
    _sinceNewest = 0;
    _seenMarks = 0;
  }

  /// Adds a decoded snapshot; stale or repeated ones are dropped.
  /// Returns false when dropped.
  bool add(SurvivorView v) {
    final q = v.stamp.toDouble();
    if (q <= _floor || (_snaps.isNotEmpty && q <= _snaps.last.q)) {
      return false;
    }
    // Marks already taken from an earlier snapshot are not shown twice.
    if (v.markCount < _seenMarks - 1000) _seenMarks = 0;
    final skip = (_seenMarks - v.firstMark).clamp(0, v.marks.length);
    if (skip > 0) v.marks.removeRange(0, skip);
    _seenMarks = math.max(_seenMarks, v.firstMark + skip + v.marks.length);
    if (!v.hasGems && _snaps.isNotEmpty) v.gems.addAll(_snaps.last.gems);
    _snaps.add(_Snap(q, v));
    _sinceNewest = 0;
    if (_snaps.length > 40) _snaps.removeRange(0, _snaps.length - 40);
    return true;
  }

  /// Advances the playback clock by [dt] seconds and returns the view to
  /// draw (null until the first snapshot). Its `marks` are only the ones
  /// that became due in this call.
  SurvivorView? frame(double dt) {
    if (_snaps.isEmpty) return null;
    _sinceNewest += dt * 1000;
    final last = _snaps.last;
    final target = last.q + _sinceNewest - delayMs;
    var at = _renderAt;
    if (at == null || (target - at).abs() > 500) {
      at = target;
    } else {
      // Keep pace with the host and slowly absorb drift (late bursts,
      // a slower or faster host clock).
      at += dt * 1000 + (target - at) * math.min(1, dt * 2);
    }
    at = math.min(at, last.q);
    _renderAt = at;

    // The pair around `at`.
    var i = 0;
    while (i + 1 < _snaps.length && _snaps[i + 1].q <= at) {
      i++;
    }
    final a = _snaps[i];
    final b = i + 1 < _snaps.length ? _snaps[i + 1] : a;
    final t = b.q > a.q ? ((at - a.q) / (b.q - a.q)).clamp(0.0, 1.0) : 1.0;

    final d = last.v;
    d.marks.clear();
    for (final s in _snaps) {
      if (s.q > at) break;
      if (s.released) continue;
      s.released = true;
      d.marks.addAll(s.marks);
    }
    // Older pairs are done.
    if (i > 0) _snaps.removeRange(0, i);

    // Moving things come from the pair, glided by `t`.
    final src = a, dst = b;
    d.foes
      ..clear()
      ..addAll(dst.foes);
    for (final f in dst.foes) {
      final to = dst.foePos[f.uid]!, from = src.foePos[f.uid] ?? to;
      f.x = from.$1 + (to.$1 - from.$1) * t;
      f.y = from.$2 + (to.$2 - from.$2) * t;
    }
    d.shots
      ..clear()
      ..addAll(dst.shots);
    for (final s in dst.shots) {
      final to = dst.shotPos[s.id];
      if (to == null) continue;
      final from = src.shotPos[s.id] ?? to;
      s.x = from.$1 + (to.$1 - from.$1) * t;
      s.y = from.$2 + (to.$2 - from.$2) * t;
      var da = to.$3 - from.$3;
      da = (da + math.pi) % (math.pi * 2) - math.pi;
      s.angle = from.$3 + da * t;
    }
    // Gems carry no id: each one glides from the nearest gem of the
    // earlier snapshot (§ 13.31), so the ones flying to a hero don't
    // jump.
    final from = dst.gemsFrom(src);
    d.gems.clear();
    for (var k = 0; k < dst.gems.length; k++) {
      final (x, y, big) = dst.gems[k];
      final (fx, fy) = from[k];
      d.gems.add((fx + (x - fx) * t, fy + (y - fy) * t, big));
    }
    d.echoes
      ..clear()
      ..addAll(dst.echoes);
    d.rifts
      ..clear()
      ..addAll(dst.rifts);
    for (final h in d.heroes) {
      final to = dst.heroes[h.id], from = src.heroes[h.id] ?? to;
      if (to == null || from == null) continue;
      h.x = from.$1 + (to.$1 - from.$1) * t;
      h.y = from.$2 + (to.$2 - from.$2) * t;
    }
    return d;
  }
}

class _Snap {
  _Snap(this.q, this.v)
      : foes = [...v.foes],
        shots = [...v.shots],
        gems = [...v.gems],
        echoes = [...v.echoes],
        rifts = [...v.rifts],
        marks = [...v.marks] {
    for (final f in foes) {
      foePos[f.uid] = (f.x, f.y);
    }
    for (final s in shots) {
      if (s.id != 0) shotPos[s.id] = (s.x, s.y, s.angle);
    }
    for (final h in v.heroes) {
      heroes[h.id] = (h.x, h.y);
    }
  }

  final double q;
  final SurvivorView v;
  final List<ViewFoe> foes;
  final List<ViewShot> shots;
  final List<(double, double, bool)> gems;
  final List<(String, double, double, bool)> echoes;
  final List<(double, double, double, double)> rifts;
  final List<(int, double, double, double)> marks;
  final foePos = <int, (double, double)>{};
  final shotPos = <int, (double, double, double)>{};
  final heroes = <String, (double, double)>{};

  _Snap? _gemSrc;
  List<(double, double)> _gemFrom = const [];

  /// Where each of this snapshot's gems was in [src]: the nearest gem of
  /// the same size within reach of a pull, or itself (§ 13.31).
  List<(double, double)> gemsFrom(_Snap src) {
    if (identical(_gemSrc, src)) return _gemFrom;
    _gemSrc = src;
    if (identical(src, this)) {
      return _gemFrom = [for (final g in gems) (g.$1, g.$2)];
    }
    const cell = 48.0, reach = 60.0;
    final grid = <int, List<int>>{};
    int key(int cx, int cy) => (cx + 4096) * 8192 + cy + 4096;
    for (var i = 0; i < src.gems.length; i++) {
      final g = src.gems[i];
      grid
          .putIfAbsent(key((g.$1 / cell).floor(), (g.$2 / cell).floor()), () => [])
          .add(i);
    }
    final used = List.filled(src.gems.length, false);
    return _gemFrom = [
      for (final g in gems)
        () {
          final cx = (g.$1 / cell).floor(), cy = (g.$2 / cell).floor();
          var best = -1;
          var bd = reach * reach;
          for (var ox = -1; ox <= 1; ox++) {
            for (var oy = -1; oy <= 1; oy++) {
              for (final i in grid[key(cx + ox, cy + oy)] ?? const <int>[]) {
                final o = src.gems[i];
                if (used[i] || o.$3 != g.$3) continue;
                final dx = o.$1 - g.$1, dy = o.$2 - g.$2;
                final dd = dx * dx + dy * dy;
                if (dd < bd) {
                  bd = dd;
                  best = i;
                }
              }
            }
          }
          if (best < 0) return (g.$1, g.$2);
          used[best] = true;
          return (src.gems[best].$1, src.gems[best].$2);
        }(),
    ];
  }
  bool released = false;
}
