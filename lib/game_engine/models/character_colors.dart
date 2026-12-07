import 'dart:math' as math;
import 'dart:typed_data';

import 'package:yaml/yaml.dart';

/// Parts of a character sprite the player can recolour
/// (docs/specs/character_colors.md § 1), in screen order.
enum CharacterPart { hair, skin, eyes, shirt, arms, pants, shoes }

/// The colours a player picked for their character (ARGB per part).
/// Empty = the sprite's own colours. JSON (`PlayerProfile` / `PlayerBuild`
/// key `col`): `{"hair": 4281545523, ...}`; unknown parts are dropped.
class CharacterColors {
  const CharacterColors([this.picks = const {}]);

  static const original = CharacterColors();

  final Map<CharacterPart, int> picks;

  bool get isEmpty => picks.isEmpty;

  int? operator [](CharacterPart p) => picks[p];

  /// [p] set to [argb] (`null`: back to the original).
  CharacterColors withPart(CharacterPart p, int? argb) {
    final m = {...picks};
    if (argb == null) {
      m.remove(p);
    } else {
      m[p] = argb;
    }
    return CharacterColors(Map.unmodifiable(m));
  }

  /// Stable key for caches: `hair=ff00..;skin=...` in part order.
  String get cacheKey => [
        for (final p in CharacterPart.values)
          if (picks[p] case final c?) '${p.name}=${c.toRadixString(16)}',
      ].join(';');

  Map<String, Object?> toJson() => {
        for (final p in CharacterPart.values)
          if (picks[p] case final c?) p.name: c,
      };

  static CharacterColors fromJson(Object? raw) {
    if (raw is! Map) return original;
    final m = <CharacterPart, int>{};
    for (final p in CharacterPart.values) {
      final v = raw[p.name];
      if (v is num) m[p] = v.toInt() & 0xFFFFFFFF;
    }
    return m.isEmpty ? original : CharacterColors(Map.unmodifiable(m));
  }

  @override
  bool operator ==(Object other) =>
      other is CharacterColors && other.cacheKey == cacheKey;

  @override
  int get hashCode => cacheKey.hashCode;
}

/// `assets/sprites/character_palettes.yaml` parsed: the swatches offered
/// per part and, per sprite id, which source colour (RGB, no alpha) is
/// which part. Pure: no Flutter.
class CharacterPalette {
  const CharacterPalette({this.swatches = const {}, this.sprites = const {}});

  static const empty = CharacterPalette();

  /// Part → offered colours (ARGB, opaque).
  final Map<CharacterPart, List<int>> swatches;

  /// Sprite id (`guerrero`, `guerrero_berserker`) → RGB → part.
  final Map<String, Map<int, CharacterPart>> sprites;

  static int? _hex(Object? v) {
    if (v is! String) return null;
    final s = v.trim().replaceFirst('#', '');
    if (s.length != 6) return null;
    return int.tryParse(s, radix: 16);
  }

  static CharacterPart? _part(Object? v) =>
      CharacterPart.values.where((p) => p.name == v).firstOrNull;

  static CharacterPalette parse(String yaml) {
    final doc = loadYaml(yaml);
    if (doc is! Map) return empty;
    final sw = <CharacterPart, List<int>>{};
    if (doc['swatches'] case final Map m) {
      for (final e in m.entries) {
        final p = _part(e.key);
        if (p == null || e.value is! List) continue;
        sw[p] = [
          for (final c in e.value as List)
            if (_hex(c) case final rgb?) 0xFF000000 | rgb,
        ];
      }
    }
    final sp = <String, Map<int, CharacterPart>>{};
    if (doc['sprites'] case final Map m) {
      for (final e in m.entries) {
        if (e.value is! Map) continue;
        final map = <int, CharacterPart>{};
        for (final c in (e.value as Map).entries) {
          final rgb = _hex(c.key), p = _part(c.value);
          if (rgb != null && p != null) map[rgb] = p;
        }
        sp['${e.key}'] = map;
      }
    }
    return CharacterPalette(swatches: sw, sprites: sp);
  }

  static double _lum(int rgb) =>
      0.299 * ((rgb >> 16) & 0xFF) +
      0.587 * ((rgb >> 8) & 0xFF) +
      0.114 * (rgb & 0xFF);

  /// Source RGB → target RGB for [spriteId] with [colors]. One source
  /// colour in a part: the pick as is; several: the lightest gets the
  /// pick and the rest the pick darkened by their luminance ratio (the
  /// shading survives).
  Map<int, int> remap(String spriteId, CharacterColors colors) {
    final map = sprites[spriteId];
    if (map == null || colors.isEmpty) return const {};
    final byPart = <CharacterPart, List<int>>{};
    for (final e in map.entries) {
      (byPart[e.value] ??= []).add(e.key);
    }
    final out = <int, int>{};
    for (final MapEntry(key: part, value: srcs) in byPart.entries) {
      final pick = colors[part];
      if (pick == null) continue;
      final target = pick & 0xFFFFFF;
      final top = srcs.map(_lum).reduce(math.max);
      for (final s in srcs) {
        final k = top <= 0 ? 1.0 : (_lum(s) / top).clamp(0.0, 1.0);
        int ch(int shift) => (((target >> shift) & 0xFF) * k).round();
        out[s] =
            srcs.length == 1 ? target : (ch(16) << 16) | (ch(8) << 8) | ch(0);
      }
    }
    return out;
  }

  /// [rgba] (RGBA bytes) with every pixel whose RGB is in [remap]
  /// replaced; alpha and transparent pixels untouched. A new list.
  static Uint8List recolor(Uint8List rgba, Map<int, int> remap) {
    final out = Uint8List.fromList(rgba);
    if (remap.isEmpty) return out;
    for (var i = 0; i + 3 < out.length; i += 4) {
      if (out[i + 3] == 0) continue;
      final rgb = (out[i] << 16) | (out[i + 1] << 8) | out[i + 2];
      final t = remap[rgb];
      if (t == null) continue;
      out[i] = (t >> 16) & 0xFF;
      out[i + 1] = (t >> 8) & 0xFF;
      out[i + 2] = t & 0xFF;
    }
    return out;
  }
}
