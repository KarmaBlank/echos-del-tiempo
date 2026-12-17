import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:echos_del_tiempo/features/world/presentation/map/view_cull.dart';

void main() {
  group('ViewCull', () {
    test('tileRange covers the view plus margin, clamped to the map', () {
      final r = ViewCull.tileRange(
          const Rect.fromLTWH(160, 80, 320, 160), 100, 100, margin: 1);
      expect(r, (x0: 9, y0: 4, x1: 31, y1: 16));
      final edge = ViewCull.tileRange(
          const Rect.fromLTWH(-40, -40, 100000, 100000), 50, 60, margin: 2);
      expect(edge, (x0: 0, y0: 0, x1: 49, y1: 59));
    });

    test('a view only touches a small share of a big town', () {
      // 640x360 px camera over a 160x120 tile town.
      final r = ViewCull.tileRange(
          const Rect.fromLTWH(800, 800, 640, 360), 160, 120, margin: 2);
      final cells = (r.x1 - r.x0 + 1) * (r.y1 - r.y0 + 1);
      expect(cells, lessThan(160 * 120 ~/ 10));
    });

    test('point, rect and tile block checks', () {
      const view = Rect.fromLTWH(0, 0, 100, 100);
      expect(ViewCull.point(view, 50, 50), isTrue);
      expect(ViewCull.point(view, 140, 50, margin: 48), isTrue);
      expect(ViewCull.point(view, 160, 50, margin: 48), isFalse);
      expect(ViewCull.rect(view, const Rect.fromLTWH(200, 200, 10, 10)),
          isFalse);
      expect(ViewCull.tiles(view, 20, 20, 2, 2, margin: 2), isFalse);
      expect(ViewCull.tiles(view, 5, 0, 2, 2, margin: 0), isTrue);
      // No camera: nothing is culled.
      expect(ViewCull.point(null, 1e9, 1e9), isTrue);
      expect(ViewCull.tiles(null, 999, 999, 1, 1), isTrue);
    });
  });
}
