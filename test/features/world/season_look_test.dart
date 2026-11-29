// The look of each season (docs/specs/weather_seasons.md § 5).
import 'dart:typed_data';

import 'package:echos_del_tiempo/features/world/presentation/map/map_themes.dart';
import 'package:echos_del_tiempo/features/world/presentation/map/season_roofs.dart';
import 'package:echos_del_tiempo/game_engine/rules/weather_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('each season changes the ground clearly; water and walls never', () {
    for (final id in ['pueblo', 'bosque_ext', 'ruinas_ext', 'abismo_ext']) {
      final plain = seasonTheme(id, null);
      expect(plain, same(mapTheme(id)));
      final looks = [for (final s in Season.values) seasonTheme(id, s)];
      for (final a in looks) {
        expect(a.water, plain.water);
        expect(a.wall, plain.wall);
        for (final b in [plain, ...looks]) {
          if (identical(a, b)) continue;
          final d = (a.grass.r - b.grass.r).abs() +
              (a.grass.g - b.grass.g).abs() +
              (a.grass.b - b.grass.b).abs();
          expect(d, greaterThan(0.1), reason: id);
        }
      }
    }
  });

  test('every season covers the roof, only over the sprite', () {
    const w = 40, h = 40;
    // A roof shape: wider as it goes down.
    final src = Uint8List(w * h * 4);
    for (var y = 4; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if ((x - 20).abs() <= y - 4) src[(y * w + x) * 4 + 3] = 255;
      }
    }
    for (final s in Season.values) {
      final out = SeasonRoofs.cover(src, w, h, s);
      var painted = 0;
      for (var i = 0; i < w * h; i++) {
        final a = out[i * 4 + 3];
        if (a == 0) continue;
        painted++;
        expect(src[i * 4 + 3], 255);
        expect(i ~/ w, lessThan(h * SeasonRoofs.roofShare));
        // Premultiplied.
        for (var k = 0; k < 3; k++) {
          expect(out[i * 4 + k], lessThanOrEqualTo(a));
        }
      }
      expect(painted, greaterThan(10), reason: s.name);
    }
  });
}
