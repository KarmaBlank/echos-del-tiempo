import 'dart:ui' as ui;

import 'package:echos_del_tiempo/features/world/presentation/map/region_light_layer.dart';
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// v0.49.61: the warm glow of a light in a cave was drawn whole, so near
/// a cave mouth it also lit the forest outside (biome_regions.md § 7.2.1).
void main() {
  tearDown(() => BiomeRegions.bind(0));

  bool indoorNear(BiomeLayout lay, int x, int y, int d) {
    for (var dy = -d; dy <= d; dy++) {
      for (var dx = -d; dx <= d; dx++) {
        if (lay.isIndoor(x + dx, y + dy)) return true;
      }
    }
    return false;
  }

  /// An indoor tile with open ground 3 tiles away (a cave mouth).
  (BiomeLayout, int, int, int, int) mouth() {
    for (var seed = 0; seed < 200; seed++) {
      BiomeRegions.bind(seed);
      final lay = biomeLayout(kBosque)!;
      for (var y = 4; y < BiomeLayout.height - 4; y++) {
        for (var x = 4; x < BiomeLayout.width - 4; x++) {
          if (!lay.isIndoor(x, y)) continue;
          for (final (dx, dy) in const [(3, 0), (-3, 0), (0, 3), (0, -3)]) {
            final ox = x + dx, oy = y + dy;
            if (!indoorNear(lay, ox, oy, 1)) return (lay, x, y, ox, oy);
          }
        }
      }
    }
    fail('no cave mouth in 200 seeds');
  }

  testWidgets('the glow of a cave light stays inside the cave',
      (tester) async {
    final (lay, x, y, ox, oy) = mouth();
    const size = 256;
    final cx = x * 16.0 + 8, cy = y * 16.0 + 8;
    final view = Rect.fromCenter(
        center: Offset(cx, cy),
        width: size.toDouble(),
        height: size.toDouble());
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..translate(-view.left, -view.top);
    final light = RegionLightLayer()
      ..drawCaveShade(c, lay, 0.6, view: view, lights: [(cx, cy, 88.0)]);
    final img = (await tester.runAsync(
        () => rec.endRecording().toImage(size, size)))!;
    final data = (await tester.runAsync(
        () => img.toByteData(format: ui.ImageByteFormat.rawRgba)))!;
    int alpha(double wx, double wy) {
      final px = (wx - view.left).floor(), py = (wy - view.top).floor();
      return data.getUint8((py * size + px) * 4 + 3);
    }

    // Lit inside, nothing outside.
    expect(alpha(cx, cy), greaterThan(0));
    expect(alpha(ox * 16.0 + 8, oy * 16.0 + 8), 0);
    light.dispose();
  });
}
