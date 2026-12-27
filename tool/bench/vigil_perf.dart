// ignore_for_file: avoid_print
// Measures what a 4-player Vigil run costs per frame on the host:
// simulation, its own view of the world, and the snapshots it sends.
// Changes nothing in the game. Build and run native for real numbers:
//   dart compile exe tool/bench/vigil_perf.dart -o build/vigil_perf.exe
//   build/vigil_perf.exe [tier]
import 'dart:convert';
import 'dart:math' as math;

import 'package:echos_del_tiempo/games/survivor/engine/survivor_catalog.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_engine.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_view.dart';
import 'package:echos_del_tiempo/games/survivor/net/survivor_session.dart';

void main(List<String> args) {
  final tier = args.isEmpty ? 0 : int.parse(args[0]);
  final e = SurvivorEngine(heroes: {
    'h': const PlayerSetup('guerrero'),
    'a': const PlayerSetup('maga'),
    'b': const PlayerSetup('paladin'),
    'c': const PlayerSetup('tirador'),
  }, seed: 3, tier: tier);
  const dt = 1 / 60;
  final ids = e.players.keys.toList();
  final sendEvery = (60 / SurvivorWire.snapshotHz).round();
  final checkpoints = [60.0, 180.0, 300.0, 420.0, 540.0, 590.0];
  var frame = 0;
  var localMark = 0;
  print('tier $tier · ${SurvivorCatalog.runSeconds.round()} s run · '
      'times in microseconds per frame (avg / p95)');
  print('t(s)  foes(near)  shots(near)  step       view-full   view-near   '
      'send-3      bytes full/near');
  String stat(List<int> v) {
    v.sort();
    final avg = v.reduce((a, b) => a + b) / v.length;
    return '${avg.toStringAsFixed(0).padLeft(5)}/${v[(v.length * 0.95).floor()].toString().padLeft(5)}';
  }

  void bots() {
    for (var i = 0; i < ids.length; i++) {
      final p = e.players[ids[i]]!;
      p.hp = p.maxHp;
      if (p.pendingPicks > 0 && p.offer.isNotEmpty) e.pick(p.id, frame % p.offer.length);
      final a = e.time * (0.35 + 0.05 * i) + i * 1.6;
      e.setInput(p.id, math.cos(a), math.sin(a));
    }
  }

  for (final cp in checkpoints) {
    while (e.time < cp - 10 && e.status == RunStatus.running) {
      bots();
      e.step(dt);
      frame++;
      localMark = e.markCount;
    }
    if (e.status != RunStatus.running) break;
    final step = <int>[], full = <int>[], near = <int>[], send = <int>[];
    var bytesFull = 0, bytesNear = 0, foesNear = 0, shotsNear = 0;
    final sw = Stopwatch();
    for (var i = 0; i < 600 && e.status == RunStatus.running; i++) {
      bots();
      sw..reset()..start();
      e.step(dt);
      step.add(sw.elapsedMicroseconds);
      frame++;
      // Today: the host's own view covers the whole map.
      sw..reset()..start();
      final s1 = e.toSnapshot(sinceMark: localMark);
      SurvivorView.fromJson(s1);
      full.add(sw.elapsedMicroseconds);
      // Measured only: the same view cut to the host's surroundings.
      final h = e.players['h']!;
      sw..reset()..start();
      final s2 = e.toSnapshot(sinceMark: localMark, viewX: h.x, viewY: h.y);
      SurvivorView.fromJson(s2);
      near.add(sw.elapsedMicroseconds);
      localMark = e.markCount;
      // Snapshots to the three other players, at the wire's rate.
      sw..reset()..start();
      if (frame % sendEvery == 0) {
        for (final id in ids.skip(1)) {
          final p = e.players[id]!;
          jsonEncode(e.toSnapshot(sinceMark: localMark, viewX: p.x, viewY: p.y));
        }
      }
      send.add(sw.elapsedMicroseconds);
      if (i == 0) {
        bytesFull = jsonEncode(s1).length;
        bytesNear = jsonEncode(s2).length;
        bool inView(double x, double y) =>
            (x - h.x).abs() < SurvivorEngine.snapshotReachX &&
            (y - h.y).abs() < SurvivorEngine.snapshotReachY;
        foesNear = e.foes.where((f) => inView(f.x, f.y)).length;
        shotsNear = e.shots.where((s) => inView(s.x, s.y)).length;
      }
    }
    print('${e.time.toStringAsFixed(0).padLeft(4)}  '
        '${'${e.foes.length}($foesNear)'.padRight(11)} '
        '${'${e.shots.length}($shotsNear)'.padRight(12)} '
        '${stat(step)}  ${stat(full)}  ${stat(near)}  ${stat(send)}  '
        '${(bytesFull / 1024).toStringAsFixed(0)}K/${(bytesNear / 1024).toStringAsFixed(0)}K');
  }
  print('status ${e.status.name} at ${e.time.toStringAsFixed(0)} s');
}
