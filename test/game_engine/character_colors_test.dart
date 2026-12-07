import 'dart:io';
import 'dart:typed_data';

import 'package:echos_del_tiempo/game_engine/models/character_colors.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/serialization/action_json.dart';
import 'package:echos_del_tiempo/game_engine/serialization/session_json.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import 'session_test_helpers.dart';

/// docs/specs/character_colors.md
void main() {
  final palette = CharacterPalette.parse(
      File('assets/sprites/character_palettes.yaml').readAsStringSync());

  group('palette file', () {
    test('every part offers 10 swatches', () {
      for (final p in CharacterPart.values) {
        expect(palette.swatches[p], hasLength(10), reason: p.name);
      }
    });

    test('every hero sprite of the manifest has a mapping', () {
      final manifest = loadYaml(
              File('assets/sprites/sprite_manifest.yaml').readAsStringSync())
          as Map;
      final ids = [
        for (final k in (manifest['characters'] as Map).keys)
          if (!'$k'.startsWith('aura_')) '$k',
      ];
      expect(ids, isNotEmpty);
      for (final id in ids) {
        expect(palette.sprites[id], isNotEmpty, reason: id);
      }
    });

    test('the outline is never mapped', () {
      for (final m in palette.sprites.values) {
        expect(m.containsKey(0x0d0d14), isFalse);
      }
    });
  });

  group('remap and recolor', () {
    const p = CharacterPalette(sprites: {
      'a': {
        0x6b3a1e: CharacterPart.hair,
        0xc0392b: CharacterPart.shirt,
        0x602010: CharacterPart.shirt,
      },
    });

    test('original colours: nothing changes', () {
      expect(p.remap('a', CharacterColors.original), isEmpty);
    });

    test('single source colour takes the pick as is', () {
      final c =
          const CharacterColors().withPart(CharacterPart.hair, 0xFF112233);
      expect(p.remap('a', c), {0x6b3a1e: 0x112233});
    });

    test('several sources keep the shading (lightest = the pick)', () {
      final c =
          const CharacterColors().withPart(CharacterPart.shirt, 0xFF8080FF);
      final r = p.remap('a', c);
      expect(r[0xc0392b], 0x8080ff);
      final dark = r[0x602010]!;
      expect(dark & 0xFF, lessThan(0xFF));
      expect(dark, isNot(0x8080ff));
    });

    test('recolor swaps matching pixels and keeps alpha', () {
      final px = Uint8List.fromList([
        0x6b, 0x3a, 0x1e, 0xFF, // hair
        0x0d, 0x0d, 0x14, 0xFF, // outline
        0x6b, 0x3a, 0x1e, 0x00, // transparent
      ]);
      final out = CharacterPalette.recolor(px, {0x6b3a1e: 0x112233});
      expect(out.sublist(0, 4), [0x11, 0x22, 0x33, 0xFF]);
      expect(out.sublist(4, 8), [0x0d, 0x0d, 0x14, 0xFF]);
      expect(out.sublist(8, 12), [0x6b, 0x3a, 0x1e, 0x00]);
      expect(px[0], 0x6b, reason: 'the source is not touched');
    });
  });

  group('serialization', () {
    final colors = const CharacterColors()
        .withPart(CharacterPart.hair, 0xFF112233)
        .withPart(CharacterPart.shoes, 0xFF445566);

    test('colors JSON round trip; junk is dropped', () {
      expect(CharacterColors.fromJson(colors.toJson()), colors);
      expect(
          CharacterColors.fromJson({'hair': 'x', 'tail': 3}).isEmpty, isTrue);
      expect(CharacterColors.fromJson(null).isEmpty, isTrue);
      expect(colors.withPart(CharacterPart.hair, null).picks.keys,
          [CharacterPart.shoes]);
    });

    test('profile keeps them; an old profile has none', () {
      final p = PlayerProfile(name: 'Ana', classId: 'guerrero', level: 1, xp: 0)
          .copyWith(colors: colors);
      final json = p.toJson();
      expect(json['col'], isNotNull);
      expect(PlayerProfile.fromJson(json).colors, colors);
      final old = Map<String, Object?>.of(json)..remove('col');
      expect(PlayerProfile.fromJson(old).colors.isEmpty, isTrue);
      final plain =
          PlayerProfile(name: 'Bo', classId: 'maga', level: 1, xp: 0).toJson();
      expect(plain.containsKey('col'), isFalse);
    });

    test('the combat build carries them over the wire (optional key)', () {
      final p = progression.normalize(
          PlayerProfile(name: 'Ana', classId: 'guerrero', level: 3, xp: 0)
              .copyWith(colors: colors));
      final b = progression.buildOf(p);
      expect(b.colors, colors);
      const codec = SessionJson();
      final j = codec.buildToJson(b);
      expect(codec.buildFromJson(j).colors, colors);
      final old = Map<String, Object?>.of(j)..remove('col');
      expect(codec.buildFromJson(old).colors.isEmpty, isTrue);
    });

    test('SetColorsAction travels as JSON (in-game COLORES)', () {
      final back = ActionJson.fromJson(ActionJson.toJson(SetColorsAction(colors)));
      expect(back, isA<SetColorsAction>());
      expect((back as SetColorsAction).colors, colors);
    });
  });
}
