// The one chest sprite of the game (docs/specs/loot.md § 23), 16 × 16
// pixel art: a wooden chest with a lid, a dark band and a gold lock, in
// the three quality tiers (wood, silver, gold), closed and open, plus the
// padlock drawn over a guarded chest. Every chest uses it: dungeon
// chests, wilds chests, mine chests and the town craft chest.
// Run `dart run tool/export_chest_sprites.dart`: writes
// assets/sprites/items/chest_*.png and the `items:` block of the manifest
// between the `# chest:start` and `# chest:end` marks. The game never
// names a file: SpriteCatalog resolves each id. Replace a PNG or its
// manifest path to change the art.
import 'dart:io';

import 'export_sprites.dart' show RgbaImage, encodePng;

/// Colours per tier: body, lid, metal (band and lock), edge.
const _tiers = {
  'wood': (0x8a5a2b, 0xb3781f, 0xffd166, 0x5a3a1a),
  'silver': (0x4a5a78, 0x7d8dae, 0xdfe6e9, 0x2a3348),
  'gold': (0xb8860b, 0xffc93c, 0xfff3b0, 0x7a5200),
};

const _outline = 0x1a1420;
const _inside = 0x2a1a10;

int _shade(int rgb, double k) {
  int ch(int s) => (((rgb >> s) & 0xff) * k).round().clamp(0, 255);
  return (ch(16) << 16) | (ch(8) << 8) | ch(0);
}

class _Pen {
  _Pen() : img = RgbaImage(16, 16);
  final RgbaImage img;

  void px(int x, int y, int rgb) {
    if (x < 0 || y < 0 || x > 15 || y > 15) return;
    final o = (y * 16 + x) * 4;
    img.pixels
      ..[o] = (rgb >> 16) & 0xff
      ..[o + 1] = (rgb >> 8) & 0xff
      ..[o + 2] = rgb & 0xff
      ..[o + 3] = 0xff;
  }

  void rect(int x, int y, int w, int h, int rgb) {
    for (var j = y; j < y + h; j++) {
      for (var i = x; i < x + w; i++) {
        px(i, j, rgb);
      }
    }
  }

  void outline() {
    final p = img.pixels;
    bool on(int x, int y) =>
        x >= 0 && y >= 0 && x < 16 && y < 16 && p[(y * 16 + x) * 4 + 3] != 0;
    final add = <(int, int)>[];
    for (var y = 0; y < 16; y++) {
      for (var x = 0; x < 16; x++) {
        if (on(x, y)) continue;
        if (on(x - 1, y) || on(x + 1, y) || on(x, y - 1) || on(x, y + 1)) {
          add.add((x, y));
        }
      }
    }
    for (final (x, y) in add) {
      px(x, y, _outline);
    }
  }
}

/// The body (rows 8–13): planks, the dark band on top, metal corners.
void _body(_Pen p, String tier, int body, int metal, int edge) {
  p.rect(1, 8, 14, 6, body);
  p.rect(1, 13, 14, 1, _shade(body, 0.75));
  for (final x in const [4, 11]) {
    p.rect(x, 9, 1, 4, _shade(body, 0.82));
  }
  p.rect(1, 8, 14, 1, edge);
  if (tier != 'wood') {
    p.rect(1, 11, 14, 1, metal);
    p.rect(1, 9, 1, 5, metal);
    p.rect(14, 9, 1, 5, metal);
  }
}

RgbaImage _closed(String tier) {
  final (body, lid, metal, edge) = _tiers[tier]!;
  final p = _Pen();
  // Lid (rows 3–7): rounded top, a light rim.
  p.rect(2, 3, 12, 1, lid);
  p.rect(1, 4, 14, 4, lid);
  p.rect(2, 4, 12, 1, _shade(lid, 1.15));
  p.rect(1, 7, 14, 1, _shade(lid, 0.8));
  if (tier != 'wood') {
    p.rect(1, 4, 1, 4, metal);
    p.rect(14, 4, 1, 4, metal);
  }
  _body(p, tier, body, metal, edge);
  // Gold lock across the seam, with a keyhole.
  p.rect(6, 6, 4, 5, metal);
  p.rect(6, 10, 4, 1, _shade(metal, 0.7));
  p.rect(7, 8, 2, 1, edge);
  p.px(7, 9, edge);
  p.outline();
  return p.img;
}

RgbaImage _open(String tier) {
  final (body, lid, metal, edge) = _tiers[tier]!;
  final p = _Pen();
  // Lid thrown back (rows 1–4), the dark inside with a glint (rows 5–7).
  p.rect(2, 1, 12, 1, _shade(lid, 0.8));
  p.rect(1, 2, 14, 3, _shade(lid, 0.7));
  p.rect(2, 2, 12, 1, lid);
  p.rect(1, 5, 14, 3, _inside);
  p.rect(5, 6, 2, 1, metal);
  p.px(10, 6, metal);
  _body(p, tier, body, metal, edge);
  p.rect(6, 8, 4, 3, metal);
  p.rect(7, 9, 2, 1, edge);
  p.outline();
  return p.img;
}

/// Padlock drawn over a guarded chest (its guardian still lives).
RgbaImage _padlock() {
  final p = _Pen();
  const iron = 0x2a2d38, light = 0x6a6f80;
  p.rect(6, 3, 4, 1, iron);
  p.rect(5, 4, 1, 3, iron);
  p.rect(10, 4, 1, 3, iron);
  p.rect(4, 7, 8, 6, iron);
  p.rect(5, 8, 6, 1, light);
  p.rect(7, 9, 2, 2, 0xff4757);
  p.outline();
  return p.img;
}

void main() {
  final sprites = <String, RgbaImage>{
    for (final t in _tiers.keys) ...{
      'chest_$t': _closed(t),
      'chest_${t}_open': _open(t),
    },
    'chest_padlock': _padlock(),
  };
  for (final e in sprites.entries) {
    File('assets/sprites/items/${e.key}.png')
        .writeAsBytesSync(encodePng(e.value));
  }
  final block = StringBuffer()
    ..writeln('  # chest:start — the one chest sprite '
        '(tool/export_chest_sprites.dart, loot.md § 23)');
  for (final k in sprites.keys) {
    block.writeln('  $k: { idle: items/$k.png, size: [16, 16] }');
  }
  // The town craft chest is the same wooden chest.
  block
    ..writeln('  vida_cofre_oficio: { idle: items/chest_wood.png, '
        'size: [16, 16] }')
    ..write('  # chest:end');
  final manifest = File('assets/sprites/sprite_manifest.yaml');
  final text = manifest.readAsStringSync();
  final start = text.indexOf('  # chest:start');
  final String next;
  if (start >= 0) {
    final end = text.indexOf('  # chest:end') + '  # chest:end'.length;
    next = text.replaceRange(start, end, block.toString());
  } else {
    final at = text.indexOf('\ntiles:');
    next = text.replaceRange(at + 1, at + 1, '$block\n');
  }
  manifest.writeAsStringSync(next);
  stdout.writeln('${sprites.length} chest sprites');
}
