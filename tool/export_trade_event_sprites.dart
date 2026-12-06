// Trade event world objects (docs/specs/trade_events.md) in procedural
// pixel art: the mother vein (one sprite per phase, each with a bigger
// crack), the collapsed gallery's rubble, the pest swarm, the legendary
// fish's shadow and the fair stall.
// Run `dart run tool/export_trade_event_sprites.dart`: writes
// assets/sprites/items/vida_tev_<id>.png. The manifest maps each
// `vida_tev_<id>` to its file; the game never names a file.
import 'dart:io';
import 'dart:math' as math;

import 'export_sprites.dart' show RgbaImage, encodePng;

const _outline = 0x1a1420;
const _rock = 0x6e6875;
const _rockDark = 0x45404c;
const _rockLight = 0x8f899a;
const _echo = 0xc08aff;
const _echoLight = 0xeedcff;
const _crack = 0x0e0a14;

class _Pen {
  _Pen(int w, int h) : img = RgbaImage(w, h);
  final RgbaImage img;
  void px(int x, int y, int rgb, [int a = 0xff]) {
    if (x < 0 || y < 0 || x >= img.width || y >= img.height) return;
    final o = (y * img.width + x) * 4;
    img.pixels
      ..[o] = (rgb >> 16) & 0xff
      ..[o + 1] = (rgb >> 8) & 0xff
      ..[o + 2] = rgb & 0xff
      ..[o + 3] = a;
  }

  bool filled(int x, int y) =>
      x >= 0 &&
      y >= 0 &&
      x < img.width &&
      y < img.height &&
      img.pixels[(y * img.width + x) * 4 + 3] > 0;

  void rect(int x, int y, int w, int h, int rgb) {
    for (var j = y; j < y + h; j++) {
      for (var i = x; i < x + w; i++) {
        px(i, j, rgb);
      }
    }
  }

  void ellipse(double cx, double cy, double rx, double ry, int rgb,
      [int a = 0xff]) {
    for (var y = 0; y < img.height; y++) {
      for (var x = 0; x < img.width; x++) {
        final dx = (x + 0.5 - cx) / rx, dy = (y + 0.5 - cy) / ry;
        if (dx * dx + dy * dy <= 1) px(x, y, rgb, a);
      }
    }
  }

  void line(int x0, int y0, int x1, int y1, int rgb) {
    final n = math.max(1, math.max((x1 - x0).abs(), (y1 - y0).abs()));
    for (var k = 0; k <= n; k++) {
      px((x0 + (x1 - x0) * k / n).round(), (y0 + (y1 - y0) * k / n).round(),
          rgb);
    }
  }

  /// A 1-px dark outline around every filled pixel.
  void outline() {
    final w = img.width, h = img.height;
    final edge = <(int, int)>[];
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (filled(x, y)) continue;
        if (filled(x - 1, y) ||
            filled(x + 1, y) ||
            filled(x, y - 1) ||
            filled(x, y + 1)) {
          edge.add((x, y));
        }
      }
    }
    for (final (x, y) in edge) {
      px(x, y, _outline);
    }
  }
}

/// The mother vein at [phase] (0 intact, 1 cracked, 2 core), 32 × 32.
RgbaImage vein(int phase) {
  final p = _Pen(32, 32);
  // Rock boulder.
  p.ellipse(16, 18, 13, 12, _rockDark);
  p.ellipse(15, 16, 12, 11, _rock);
  p.ellipse(12, 12, 5, 4, _rockLight);
  // Echo veins pulsing through it.
  p.line(6, 20, 12, 14, _echo);
  p.line(12, 14, 18, 17, _echo);
  p.line(18, 17, 25, 10, _echo);
  p.line(14, 25, 18, 17, _echo);
  p.px(12, 13, _echoLight);
  p.px(24, 10, _echoLight);
  // Cracks: one per phase, the core shows at the last one.
  if (phase >= 1) {
    p.line(9, 7, 13, 12, _crack);
    p.line(13, 12, 11, 17, _crack);
    p.line(11, 17, 15, 22, _crack);
  }
  if (phase >= 2) {
    p.line(22, 6, 19, 12, _crack);
    p.line(19, 12, 23, 18, _crack);
    p.line(23, 18, 20, 26, _crack);
    p.ellipse(16, 17, 4, 4, _echo);
    p.ellipse(16, 16, 2, 2, _echoLight);
  }
  p.outline();
  return p.img;
}

/// The collapsed gallery's rubble pile, 32 × 32.
RgbaImage rubble() {
  final p = _Pen(32, 32);
  p.ellipse(16, 23, 14, 7, _rockDark);
  p.ellipse(9, 20, 6, 5, _rock);
  p.ellipse(22, 19, 7, 6, _rock);
  p.ellipse(15, 14, 6, 5, _rockLight);
  p.ellipse(16, 15, 3, 2, _rock);
  // A broken beam across the pile.
  p.line(4, 12, 27, 22, 0x5c3a20);
  p.line(4, 13, 27, 23, 0x8a5a32);
  p.outline();
  return p.img;
}

/// The legendary fish's shadow under the water, 32 × 16 (it faces right).
RgbaImage legendShadow() {
  final p = _Pen(32, 16);
  const deep = 0x0b1a2a, mid = 0x16304a;
  p.ellipse(14, 8, 11, 5, deep);
  p.ellipse(15, 7, 7, 2.5, mid);
  // Tail fin.
  for (var i = 0; i < 6; i++) {
    p.line(3 - i ~/ 2, 8, 0, 3 + i, deep);
    p.line(3 - i ~/ 2, 8, 0, 13 - i, deep);
  }
  // Dorsal fin and the echo glint of its eye.
  p.line(12, 3, 17, 2, deep);
  p.line(12, 3, 15, 4, deep);
  p.px(22, 7, _echo);
  return p.img;
}

/// The pest swarm: three echo-beetles chewing a leaf, 16 × 16.
RgbaImage pest() {
  final p = _Pen(16, 16);
  const leaf = 0x5fa04a, leafDark = 0x3c6e2e, shell = 0x7a2f8a, spot = 0xff648b;
  p.ellipse(8, 11, 7, 4, leafDark);
  p.ellipse(8, 10.5, 6, 3, leaf);
  p.line(2, 11, 14, 10, leafDark);
  for (final (x, y) in [(4, 7), (10, 6), (8, 10)]) {
    p.ellipse(x + 0.5, y + 0.5, 2, 1.6, shell);
    p.px(x, y - 1, spot);
    p.px(x + 1, y + 1, _echoLight);
  }
  p.outline();
  return p.img;
}

/// The fair stall: a wooden counter under a striped awning with an
/// echo-violet pennant, 32 × 32.
RgbaImage fairStall() {
  final p = _Pen(32, 32);
  const wood = 0x8a5a32, woodDark = 0x5c3a20, cloth = 0xe0b860, cloth2 = 0xc0482f;
  // Posts.
  p.rect(4, 10, 2, 20, woodDark);
  p.rect(26, 10, 2, 20, woodDark);
  // Striped awning.
  for (var x = 2; x < 30; x++) {
    final col = (x ~/ 4).isEven ? cloth : cloth2;
    p.rect(x, 6, 1, 6, col);
    if (x % 4 == 1) p.px(x, 12, col);
  }
  // Pennant on top.
  p.rect(15, 1, 1, 5, woodDark);
  p.line(16, 1, 20, 3, _echo);
  p.line(16, 2, 19, 3, _echo);
  // Counter with goods.
  p.rect(3, 20, 26, 9, wood);
  p.rect(3, 20, 26, 2, woodDark);
  p.ellipse(9, 19, 3, 2, 0x5fa04a);
  p.ellipse(16, 19, 3, 2, 0x6aa8d8);
  p.ellipse(23, 19, 3, 2, _echo);
  p.outline();
  return p.img;
}

void main() {
  final out = <String, RgbaImage>{
    'vein_0': vein(0),
    'vein_1': vein(1),
    'vein_2': vein(2),
    'rubble': rubble(),
    'legend_shadow': legendShadow(),
    'pest': pest(),
    'fair_stall': fairStall(),
  };
  for (final e in out.entries) {
    File('assets/sprites/items/vida_tev_${e.key}.png')
        .writeAsBytesSync(encodePng(e.value));
  }
  stdout.writeln('${out.length} trade event sprites written.');
}
