// The axe (cozy_life.md § 3.1) in procedural pixel art, 16 x 16.
//
// Run with `dart run tool/export_axe_sprite.dart`. It writes
// assets/sprites/items/vida_hacha.png; SpriteCatalog resolves it as
// `items.vida_hacha` through sprite_manifest.yaml.
import 'export_sprites.dart' show RgbaImage;
import 'pixel_pen.dart';

const _wood = 0x8a5a32;
const _woodLight = 0xb07a46;
const _iron = 0x6e7686;
const _ironDark = 0x3a3e4a;
const _edge = 0xd8dde6;

RgbaImage axe() {
  final p = Pen(16, 16);
  // Handle, from the bottom left to the head.
  for (var i = 0; i < 11; i++) {
    p.rect(2 + i, 13 - i, 2, 1, _wood);
    p.rect(2 + i, 12 - i, 1, 1, _woodLight);
  }
  // Head: socket, cheek and bright edge.
  p.rect(8, 2, 5, 5, _ironDark);
  p.rect(7, 3, 5, 5, _iron);
  p.rect(5, 2, 3, 7, _iron);
  p.rect(4, 1, 1, 8, _edge);
  p.rect(5, 8, 2, 1, _edge);
  p.outline();
  return p.img;
}

void main() {
  writePng('assets/sprites/items/vida_hacha.png', axe());
}
