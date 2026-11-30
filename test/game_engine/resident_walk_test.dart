import 'dart:math' as math;

import 'package:echos_del_tiempo/game_engine/data/construction_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/resident_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/resident_walk_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/sky_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_access.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// Daytime walks of the residents (overworld_biomes.md § 10.1).
void main() {
  const ids = ['ilda', 'brann', 'oren'];

  TownState town() {
    var s = const TownState();
    for (final id in ids) {
      TownState? next;
      for (var y = 2; y < 20 && next == null; y++) {
        for (var x = 2; x < 30 && next == null; x++) {
          next = TownRules.place(s, kCasaId, x, y).town;
        }
      }
      final free = next!.builds
          .lastWhere((b) => b.kind == BuildKind.casa && b.resident == null);
      s = next
          .withBuild(free.copyWith(resident: id))
          .withResident(ResidentState(id, invited: true, house: 1));
    }
    return s;
  }

  (double, double) at(TownState s, String id, double t) =>
      ResidentRules.position(s, id, t, night: false)!;

  test('solo pisan tiles por donde se puede caminar, nunca agua', () {
    final s = town();
    final walk = TownAccess.reach(s);
    final (ox, oy) = s.origin;
    for (final id in ids) {
      for (var t = 0.0; t < 900; t += 0.5) {
        final (x, y) = at(s, id, t);
        final tile = ((x / 16).floor() - ox, (y / 16).floor() - oy);
        expect(walk, contains(tile), reason: '$id a los $t s');
      }
    }
  });

  test('van lejos de su casa y nunca saltan', () {
    final s = town();
    for (final id in ids) {
      final (hx, hy) = at(s, id, 0);
      var far = 0.0;
      var (px, py) = (hx, hy);
      for (var t = 0.0; t < 900; t += 0.1) {
        final (x, y) = at(s, id, t);
        final step = math.max((x - px).abs(), (y - py).abs());
        expect(step, lessThanOrEqualTo(16 * 0.1 / ResidentWalkRules.stepSec + 0.01),
            reason: '$id a los $t s');
        far = math.max(far, (x - hx).abs() + (y - hy).abs());
        (px, py) = (x, y);
      }
      expect(far, greaterThan(16 * 5), reason: id);
    }
  });

  test('cada uno lleva su ritmo', () {
    final s = town();
    expect({for (final id in ids) ResidentWalkRules.cycle(id)}, hasLength(3));
    bool moving(String id, double t) => at(s, id, t) != at(s, id, t + 0.2);
    for (var i = 0; i < ids.length; i++) {
      for (var j = i + 1; j < ids.length; j++) {
        var differ = 0;
        for (var t = 0.0; t < 600; t++) {
          if (moving(ids[i], t) != moving(ids[j], t)) differ++;
        }
        expect(differ, greaterThan(100), reason: '${ids[i]} y ${ids[j]}');
      }
    }
  });

  test('al anochecer ya volvió a su puerta', () {
    final base = town();
    TownState sky(double clock) =>
        base.copyWith(sky: SkyState(day: 2, seed: 1, clock: clock));
    final dusk = sky(SkyRules.daySec);
    for (final id in ids) {
      final door = at(dusk, id, 0);
      for (var t = 0.0; t < 300; t += 7) {
        expect(at(dusk, id, t), door);
      }
    }
  });
}
