import 'dart:math' as math;

import 'package:echos_del_tiempo/games/survivor/engine/survivor_engine.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_view.dart';
import 'package:echos_del_tiempo/games/survivor/net/snapshot_buffer.dart';
import 'package:flutter_test/flutter_test.dart';

/// A snapshot at host time [q] ms with one foe at x = q / 10 (it walks
/// 100 units a second) and the marks [first]..[first + count).
SurvivorView snap(int q, {int first = 0, int count = 0}) =>
    SurvivorView.fromJson({
      't': 's',
      'q': q,
      'mc': first + count,
      'm0': first,
      'p': const [],
      'e': [
        [7, 0, q / 10, 0, 100, 0, 0, 0]
      ],
      'm': [
        for (var i = 0; i < count; i++) [0, first + i, 0, 1]
      ],
    });

void main() {
  test('foes glide at an even pace despite late and lost snapshots', () {
    final rnd = math.Random(4);
    final buf = SnapshotBuffer();
    // Arrival times: every 66 ms, up to 40 ms late, one in five lost.
    final arrivals = <(double, int)>[];
    for (var q = 0; q < 6000; q += 66) {
      if (rnd.nextInt(5) == 0) continue;
      arrivals.add((q + 30 + rnd.nextDouble() * 40, q));
    }
    arrivals.sort((a, b) => a.$1.compareTo(b.$1));
    var next = 0;
    double? last;
    var worst = 0.0;
    for (var now = 0.0; now < 6000; now += 1000 / 60) {
      while (next < arrivals.length && arrivals[next].$1 <= now) {
        buf.add(snap(arrivals[next].$2));
        next++;
      }
      final v = buf.frame(1 / 60);
      if (v == null || v.foes.isEmpty) continue;
      final x = v.foes.single.x;
      if (last != null && now > 500) {
        expect(x, greaterThanOrEqualTo(last - 1e-6), reason: 'never back');
        worst = math.max(worst, x - last);
      }
      last = x;
    }
    // 100 units/s at 60 fps is 1.67 a frame; a step would be ~6.6+.
    expect(worst, lessThan(3.5));
  });

  test('marks repeated by later snapshots show once', () {
    final buf = SnapshotBuffer(delayMs: 0);
    var shown = 0;
    // Each snapshot repeats the marks of the two before (window of 3).
    for (var k = 0; k < 10; k++) {
      final first = (k < 2 ? 0 : k - 2) * 2;
      buf.add(snap(k * 66, first: first, count: (k + 1) * 2 - first));
      shown += buf.frame(0.066)!.marks.length;
    }
    expect(shown, 20);
  });

  test('a lost snapshot does not lose its marks', () {
    final buf = SnapshotBuffer(delayMs: 0);
    var shown = 0;
    buf.add(snap(0, first: 0, count: 2));
    shown += buf.frame(0.066)!.marks.length;
    // q 66 (marks 2..3) is lost; q 132 repeats from 0.
    buf.add(snap(132, first: 0, count: 6));
    shown += buf.frame(0.132)!.marks.length;
    expect(shown, 6);
  });

  test('late and stale snapshots are dropped', () {
    final buf = SnapshotBuffer();
    expect(buf.add(snap(200)), isTrue);
    expect(buf.add(snap(133)), isFalse);
    expect(buf.add(snap(200)), isFalse);
    buf.reset();
    // A late one of the ended run.
    expect(buf.add(snap(150)), isFalse);
    expect(buf.add(snap(266)), isTrue);
  });

  test('a snapshot only carries what is near its reader', () {
    final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
    for (var i = 0; i < 60 * 40; i++) {
      e.step(1 / 60);
    }
    final p = e.players['h']!;
    final all = SurvivorView.fromJson(e.toSnapshot());
    final near = SurvivorView.fromJson(
        e.toSnapshot(viewX: p.x + 5000, viewY: p.y));
    expect(all.foes, isNotEmpty);
    expect(near.foes.length, lessThan(all.foes.length));
    expect(near.heroes.length, all.heroes.length);
  });

  test('the dash crosses its distance over several frames', () {
    final e = SurvivorEngine(heroes: {'h': const PlayerSetup('guerrero')});
    final p = e.players['h']!;
    e.foes.clear();
    e.setInput('h', 1, 0);
    e.step(1 / 60);
    e.setInput('h', 0, 0);
    final x0 = p.x;
    e.useActive('h');
    e.step(1 / 60);
    final first = p.x - x0;
    expect(first, greaterThan(5));
    expect(first, lessThan(30), reason: 'no instant jump');
    for (var i = 0; i < 20; i++) {
      e.step(1 / 60);
    }
    expect(p.x - x0, closeTo(130, 12));
    expect(p.dashLeft, lessThanOrEqualTo(0));
  });
}
