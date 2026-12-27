import 'dart:ui';

import 'package:echos_del_tiempo/features/world/presentation/map/world_frame.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const virtual = Size(480, 288);
  group('el mapa llena el área de juego (v0.49.88)', () {
    for (final view in const [
      Rect.fromLTWH(0, 0, 1740, 966),
      Rect.fromLTWH(0, 0, 1130, 644),
      Rect.fromLTWH(0, 0, 1920, 1080),
    ]) {
      test('sin bandas negras en ${view.size}', () {
        for (final level in [-2, 0, 2]) {
          final f = WorldFrame.cover(view, virtual, level);
          expect(f.dst.contains(view.topLeft), isTrue);
          expect(f.dst.left <= view.left && f.dst.right >= view.right, isTrue);
          expect(f.dst.top <= view.top && f.dst.bottom >= view.bottom, isTrue);
          expect(f.pixelScale, isNotNull);
        }
      });
      test('pueblo chico: la menor escala entera que cubre en ${view.size}',
          () {
        const town = Size(400, 240);
        final f = WorldFrame.cover(view, virtual, -3, world: town);
        // Lo visible (px del mundo) entra en el pueblo...
        expect(f.imageW <= town.width && f.imageH <= town.height, isTrue);
        // ...y con una escala menos ya no entraría.
        final p = f.pixelScale!;
        expect(
            view.width / (p - 1) > town.width ||
                view.height / (p - 1) > town.height,
            isTrue);
      });
    }
  });

  test('recording scene: covers any window at a whole scale, centred', () {
    for (final (size, p) in const [(Size(1920, 1080), 4), (Size(1080, 1920), 6)]) {
      final view = Offset.zero & size;
      final f = WorldFrame.scene(view, virtual, p);
      expect(f.pixelScale, p);
      expect(f.dst.width, f.imageW * p);
      expect(f.dst.left <= 0 && f.dst.right >= size.width, isTrue);
      expect(f.dst.top <= 0 && f.dst.bottom >= size.height, isTrue);
      expect((f.dst.center - view.center).distance, lessThan(p * 1.5));
    }
  });
}
