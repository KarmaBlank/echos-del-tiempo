import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/features/world/presentation/map/tile_painter.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Cave plants of a dry cavern (biome_exploration.md § 2) sit on the cave
/// floor: the corners of the tile (outside the bush) are the same pixels
/// as a plain cave floor tile, never a square of outdoor grass (v0.49.82).
void main() {
  Future<Uint8List> tile(WidgetTester tester, String ch, {required bool cave}) async {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    String? at(int x, int y) => x == 5 && y == 5 ? ch : Tile.floor;
    TilePainter().draw(c, ch, 0, 0, 'cavernas_ext', 5, 5,
        t: 0, gateOpen: false, lobby: true, at: at, cave: cave);
    final img = (await tester
        .runAsync(() => rec.endRecording().toImage(16, 16)))!;
    final data = (await tester.runAsync(
        () => img.toByteData(format: ui.ImageByteFormat.rawRgba)))!;
    return data.buffer.asUint8List();
  }

  int px(Uint8List d, int x, int y) {
    final i = (y * 16 + x) * 4;
    return d[i] << 24 | d[i + 1] << 16 | d[i + 2] << 8 | d[i + 3];
  }

  const corners = [(0, 0), (15, 0), (0, 15), (15, 15)];

  testWidgets('a bush in a cave keeps the cave floor around it',
      (tester) async {
    final floor = await tile(tester, Tile.floor, cave: true);
    for (final ch in [Tile.forage, Tile.forageUsed]) {
      final bush = await tile(tester, ch, cave: true);
      for (final (x, y) in corners) {
        expect(px(bush, x, y), px(floor, x, y), reason: '$ch at ($x, $y)');
      }
    }
    // Outdoors it still stands on grass (not the cave floor).
    final out = await tile(tester, Tile.forage, cave: false);
    expect(corners.any((p) => px(out, p.$1, p.$2) != px(floor, p.$1, p.$2)),
        isTrue);
  });
}
