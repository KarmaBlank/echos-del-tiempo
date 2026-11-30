// Town lights found out in the world (cozy_life.md § 2.0): mine
// mushrooms, an echo crystal, a glowing shore plant and a magitech lamp.
// 16x16 procedural pixel art, one letter per colour.
//
// Run with `dart run tool/export_town_light_sprites.dart`. It writes
// assets/sprites/items/vida_decor_<id>.png. The game never names the
// files: SpriteCatalog resolves them through sprite_manifest.yaml.
import 'dart:io';

import 'export_sprites.dart' show RgbaImage, encodePng;

const _colors = <String, int>{
  'o': 0x1a1420, // outline
  's': 0x8a8f9a, 'd': 0x5e6270, // stone
  'v': 0x8a5cd6, 'V': 0xc8b8ff, 'w': 0xf3edff, // violet
  'm': 0xd8cbb8, 'n': 0xa08f80, // stalk
  'b': 0x2f7fb8, 'c': 0x6fd3ff, 'C': 0xe4f8ff, // blue
  'g': 0x2a5a4a, 'G': 0x3a8a6a, 'l': 0x9affe0, 'L': 0xe6fff7, // green
  'y': 0xc9a24a, 'Y': 0xf0d68a, 'z': 0x7a5a26, // brass
};

const _art = <String, List<String>>{
  'glow_mushroom': [
    '................',
    '................',
    '................',
    '......oooo......',
    '.....oVVVVo.....',
    '....oVwVVwVo....',
    '....ovvVVvvo....',
    '.ooo.oommoo.....',
    'oVVVo.omno.ooo..',
    'oVwVo.omnooVVVo.',
    'ovvvo.omnooVwVo.',
    '.omo..omno.ovvo.',
    '.omno.omno.omno.',
    '.omno.omno.omno.',
    '..oooooooooooo..',
    '................',
  ],
  'echo_crystal': [
    '................',
    '.......oo.......',
    '......oCco......',
    '......oCco......',
    '.....oCCcbo.....',
    '.....oCCcbo.oo..',
    '.oo..oCCcbooCbo.',
    'oCco.oCCcbooCbo.',
    'oCcboocCcbocCbo.',
    'oCcboocCcbocCbo.',
    'oCcboocccboccbo.',
    '.occboccbboccbo.',
    '.ooooooooooooo..',
    '.osssdssdsssdo..',
    '..oooooooooooo..',
    '................',
  ],
  'glow_plant': [
    '................',
    '.......oo.......',
    '......olLo......',
    '......ollo......',
    '.oo....oo...oo..',
    'olLo...oGo.olLo.',
    'ollo...oGo.ollo.',
    '.oo.oo.oGo..oo..',
    '.oGooGooGo.oGo..',
    '.oGooGGoGooGGo..',
    '..oGo.oGGoGGo...',
    '..oGGooGGGGo....',
    '...oGGgGGGo.....',
    '....oggGggo.....',
    '.....oooooo.....',
    '................',
  ],
  'relic_lamp': [
    '......oooo......',
    '.....oyYYzo.....',
    '....oyooooyo....',
    '...oyoVVVVozo...',
    '...oYoVwwVozo...',
    '...oYoVwwVozo...',
    '...oyovVVvozo...',
    '....oyoooozo....',
    '.....oyYyzo.....',
    '......oyzo......',
    '......oYzo......',
    '......oyzo......',
    '.....ooyzoo.....',
    '....osssssdo....',
    '....odddddoo....',
    '....oooooooo....',
  ],
};

void main() {
  for (final e in _art.entries) {
    final img = RgbaImage(16, 16);
    for (var y = 0; y < 16; y++) {
      for (var x = 0; x < 16; x++) {
        final rgb = _colors[e.value[y][x]];
        if (rgb == null) continue;
        final o = (y * 16 + x) * 4;
        img.pixels
          ..[o] = (rgb >> 16) & 0xff
          ..[o + 1] = (rgb >> 8) & 0xff
          ..[o + 2] = rgb & 0xff
          ..[o + 3] = 0xff;
      }
    }
    File('assets/sprites/items/vida_decor_${e.key}.png')
        .writeAsBytesSync(encodePng(img));
  }
  stdout.writeln('Wrote ${_art.length} town light sprites.');
}
