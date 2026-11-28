import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/app/theme/pixel_label.dart';
import 'package:echos_del_tiempo/features/combat/presentation/game_sprites.dart';
import 'package:echos_del_tiempo/features/combat/presentation/sprite_catalog.dart';
import 'package:echos_del_tiempo/features/world/presentation/map/map_labels.dart';
import 'package:echos_del_tiempo/features/world/presentation/map/map_themes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../real_fonts.dart';

/// Overhead name + quest mark (exploration.md § "Etiquetas sobre la
/// cabeza"). `PREVIEW=1 flutter test <this file>` also writes
/// `docs/preview/npc_overhead/`.
final _preview = Platform.environment['PREVIEW'] != null;
const _out = 'docs/preview/npc_overhead';
final _identity = Float64List.fromList(
    [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);

const _vw = 160.0, _vh = 90.0;

/// One NPC on screen: drawn position (world px) and its mark.
typedef _Npc = ({String id, String name, double x, double y, String? mark});

List<MapTextLabel> _stack(_Npc n) => overheadLabels(
    _identity, n.name, n.mark, n.x, n.y - 14,
    nameColor: TownPalette.label, markColor: TownPalette.request);

/// Screen px boxes of the pixels of [color] in [img].
Rect? _bounds(ByteData px, int w, int h, Color color, Rect area) {
  final c = color.toARGB32();
  double? l, t, r, b;
  for (var y = area.top.toInt(); y < area.bottom.toInt(); y++) {
    for (var x = area.left.toInt(); x < area.right.toInt(); x++) {
      if (x < 0 || y < 0 || x >= w || y >= h) continue;
      final o = (y * w + x) * 4;
      final argb = (px.getUint8(o + 3) << 24) |
          (px.getUint8(o) << 16) |
          (px.getUint8(o + 1) << 8) |
          px.getUint8(o + 2);
      if (argb != c) continue;
      l = l == null || x < l ? x.toDouble() : l;
      r = r == null || x + 1 > r ? x + 1.0 : r;
      t = t == null || y < t ? y.toDouble() : t;
      b = b == null || y + 1 > b ? y + 1.0 : b;
    }
  }
  return l == null ? null : Rect.fromLTRB(l, t!, r!, b!);
}

Future<ui.Image> _render(List<_Npc> npcs, int scale, PixelLabelPen pen,
    {GameSprites? sprites}) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final dst = Rect.fromLTWH(0, 0, _vw * scale, _vh * scale);
  if (sprites != null) {
    c.save();
    c.scale(scale.toDouble());
    c.drawRect(const Rect.fromLTWH(0, 0, _vw, _vh),
        Paint()..color = const Color(0xFF4E7A3A));
    for (var x = 0.0; x < _vw; x += 16) {
      for (var y = 0.0; y < _vh; y += 16) {
        if (((x + y) / 16) % 2 == 0) {
          c.drawRect(Rect.fromLTWH(x, y, 16, 16),
              Paint()..color = const Color(0xFF557F3F));
        }
      }
    }
    for (final n in npcs) {
      final im = sprites.lifeIcon('npc_${n.id}', 'herramienta');
      if (im == null) continue;
      final w = im.width.toDouble(), h = im.height.toDouble();
      c.drawImageRect(
          im,
          Rect.fromLTWH(0, 0, w, h),
          Rect.fromLTWH((n.x - w / 2).roundToDouble(), n.y + 6 - h, w, h),
          SpriteCatalog.pixelPaint());
    }
    c.restore();
  }
  paintMapLabels(c, [for (final n in npcs) ..._stack(n)], dst, _vw, pen);
  return rec.endRecording().toImage(dst.width.toInt(), dst.height.toInt());
}

void main() {
  test('name and mark share one snapped anchor across walking frames', () {
    for (var f = 0; f < 40; f++) {
      final x = 50 + f * 0.37, y = 60 + (f % 3) * 0.21;
      final s = _stack((id: 'ilda', name: 'Ilda', x: x, y: y, mark: '?'));
      expect(s, hasLength(2));
      final at = overheadAnchor(x, y - 14);
      for (final l in s) {
        expect(l.x, at.dx);
        expect(l.y, at.dy);
        expect(l.x, l.x.roundToDouble());
        expect(l.y, l.y.roundToDouble());
        // Never ranked: the de-overlap pass cannot detach it.
        expect(l.priority, isNull);
        // Rigid: the offset to the NPC stays within one rounding px.
        expect((l.x - x).abs(), lessThanOrEqualTo(0.5));
        expect(l.y - (y - 14), inInclusiveRange(-0.5, 0.5));
      }
      expect(s[1].stackedOn, s[0].worldSize);
    }
  });

  test('mark alone keeps the anchor; stack gap is whole px at any zoom', () {
    final s = _stack((id: 'ilda', name: '', x: 10, y: 30, mark: '!'));
    expect(s.single.stackedOn, isNull);
    expect(s.single.y, 16);
    for (var k = 1.0; k <= 8; k++) {
      final g = overheadStackGap(kOverheadNameSize, k);
      expect(g, g.roundToDouble());
      expect(g, greaterThan(PixelLabelPen.screenSize(kOverheadNameSize, k)));
    }
  });

  test('stagger only lifts overlapping stacks, never sideways', () {
    final up = staggerOverheads([
      const Rect.fromLTWH(0, 40, 40, 10),
      const Rect.fromLTWH(30, 42, 40, 10), // lower: keeps its place
      const Rect.fromLTWH(200, 40, 40, 10),
    ], 12);
    expect(up, [12.0, 0.0, 0.0]);
  });

  testWidgets('render: mark sits centered right above its own name',
      (tester) async {
    await loadRealFonts(tester);
    final pen = PixelLabelPen();
    for (final scale in [3, 5]) {
      // Two NPCs close together, and one walking at a fractional x.
      const npcs = <_Npc>[
        (id: 'ilda', name: 'ILDA', x: 60.4, y: 60, mark: '?'),
        (id: 'velda', name: 'VELDA', x: 76, y: 60, mark: '!'),
      ];
      final img = (await tester.runAsync(() => _render(npcs, scale, pen)))!;
      final px = (await tester.runAsync(() => img.toByteData()))!;
      for (final n in npcs) {
        final sx = n.x.roundToDouble() * scale;
        final ny = (n.y - 14) * scale;
        final area = Rect.fromLTRB(sx - 6 * scale, ny - 40 * scale,
            sx + 6 * scale, ny + 2 * scale);
        final mark =
            _bounds(px, img.width, img.height, TownPalette.request, area);
        expect(mark, isNotNull, reason: '${n.name} @x$scale');
        expect((mark!.center.dx - sx).abs(), lessThanOrEqualTo(scale + 1.0),
            reason: '${n.name} mark x @x$scale');
        final name = _bounds(
            px,
            img.width,
            img.height,
            TownPalette.label,
            Rect.fromLTRB(sx - 2, ny - 30 * scale, sx + 2, ny + 2 * scale));
        expect(name, isNotNull, reason: '${n.name} name @x$scale');
        expect(mark.bottom, lessThanOrEqualTo(name!.top),
            reason: '${n.name} mark above name @x$scale');
      }
    }
  });

  testWidgets('preview: NPC overhead at zoom 0 and +2', (tester) async {
    if (!_preview) return;
    await loadRealFonts(tester);
    final sprites = await tester.runAsync(() async {
      final cat = await SpriteCatalog.load();
      await cat.loadProcedural();
      return GameSprites.load(cat);
    });
    final pen = PixelLabelPen();
    const npcs = <_Npc>[
      (id: 'ilda', name: 'ILDA', x: 40.4, y: 52, mark: '?'),
      (id: 'velda', name: 'VELDA', x: 58, y: 54, mark: '!'),
      (id: 'kael', name: 'KAEL', x: 104, y: 50, mark: null),
      (id: 'brann', name: 'BRANN', x: 128.6, y: 70, mark: '?'),
    ];
    // Base pixel scale 3 (fit of a 480 px tall window), zoom 0 and +2.
    for (final (level, scale) in [(0, 3), (2, 5)]) {
      final png = await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        final img = await _render(npcs, scale, pen, sprites: sprites);
        return img.toByteData(format: ui.ImageByteFormat.png);
      });
      Directory(_out).createSync(recursive: true);
      File('$_out/town_zoom_${level == 0 ? '0' : '+$level'}.png')
          .writeAsBytesSync(png!.buffer.asUint8List());
    }
  });
}
