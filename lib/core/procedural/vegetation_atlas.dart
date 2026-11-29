import 'dart:ui' as ui;

import '../../game_engine/procedural/vegetation.dart';
import '../../game_engine/procedural/vegetation_season.dart';
import '../../game_engine/rules/weather_rules.dart' show Season;

/// Cached images of the procedural vegetation
/// (docs/specs/procedural_vegetation.md § 4): every biome × species ×
/// variant generated ONCE into a `ui.Image`, or the PNG override of that
/// species when there is one. The map never generates while drawing.
class VegetationAtlas {
  VegetationAtlas(this.doc);

  final VegetationDoc doc;
  final Map<String, List<ui.Image>> _images = {};
  final Map<String, List<VegetationSprite>> _sprites = {};
  final Set<String> _overridden = {};

  final Map<(String, Season), List<ui.Image>> _seasonal = {};
  final Map<(String, Season), List<VegetationPalette>> _palettes = {};

  static String _key(String biome, VegetationSpecies s) => '$biome/${s.name}';

  /// Builds the atlas. [override] returns the PNG override image of a
  /// manifest key ([VegetationDoc.spriteKey]) or `null`; an override wins
  /// over the generator for every variant of that species.
  static Future<VegetationAtlas> build(VegetationDoc doc,
      {Future<ui.Image?> Function(String spriteKey)? override,
      required Future<ui.Image> Function(VegetationSprite, VegetationPalette)
          toImage}) async {
    final a = VegetationAtlas(doc);
    for (final b in doc.biomes.values) {
      for (final MapEntry(key: s, value: p) in b.species.entries) {
        final k = _key(b.id, s);
        ui.Image? png;
        try {
          png = await override?.call(VegetationDoc.spriteKey(b.id, s));
        } catch (_) {}
        if (png != null) {
          a._images[k] = [png];
          a._overridden.add(k);
          continue;
        }
        final sprites = [
          for (var v = 0; v < p.variants; v++)
            VegetationGenerator.generate(p.params(s, v)),
        ];
        a._sprites[k] = sprites;
        a._images[k] = [for (final sp in sprites) await toImage(sp, b.palette)];
        // Every season too (weather_seasons.md § 5).
        for (final season in Season.values) {
          final pals = a._palettes[(k, season)] = [
            for (var v = 0; v < sprites.length; v++)
              seasonVegetation(b.palette, s, v, season),
          ];
          a._seasonal[(k, season)] = [
            for (var v = 0; v < sprites.length; v++)
              await toImage(sprites[v], pals[v]),
          ];
        }
      }
    }
    return a;
  }

  /// `true` if [biome]/[s] uses a PNG override.
  bool isOverridden(String biome, VegetationSpecies s) =>
      _overridden.contains(_key(biome, s));

  /// With [season], how it looks then (a PNG override never changes).
  ui.Image? image(String biome, VegetationSpecies s, int variant,
      [Season? season]) {
    final k = _key(biome, s);
    final l =
        (season == null ? null : _seasonal[(k, season)]) ?? _images[k];
    if (l == null || l.isEmpty) return null;
    return l[variant % l.length];
  }

  /// Generated sprite (sway pixels); `null` when overridden by a PNG.
  VegetationSprite? sprite(String biome, VegetationSpecies s, int variant) {
    final l = _sprites[_key(biome, s)];
    if (l == null || l.isEmpty) return null;
    return l[variant % l.length];
  }

  /// Colours of that image.
  VegetationPalette palette(
      VegetationBiome biome, VegetationSpecies s, int variant,
      [Season? season]) {
    final l = season == null ? null : _palettes[(_key(biome.id, s), season)];
    return l == null || l.isEmpty ? biome.palette : l[variant % l.length];
  }

  /// Tree image of the tile with hash [h] in [themeId], or `null`.
  (ui.Image, VegetationSprite?, VegetationBiome)? tree(String themeId, int h,
      [Season? season]) {
    final b = doc.biomeOf(themeId);
    if (b == null) return null;
    final pick = VegetationDoc.pickTree(b, h);
    if (pick == null) return null;
    final im = image(b.id, pick.$1, pick.$2, season);
    if (im == null) return null;
    return (im, sprite(b.id, pick.$1, pick.$2), b);
  }

  /// Bush image of the tile with hash [h] in [themeId], or `null`.
  ui.Image? bush(String themeId, int h, [Season? season]) {
    final b = doc.biomeOf(themeId);
    if (b == null || !b.species.containsKey(VegetationSpecies.bush)) return null;
    return image(b.id, VegetationSpecies.bush, (h >> 9) % 8, season);
  }
}
