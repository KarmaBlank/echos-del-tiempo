import '../rules/weather_rules.dart';
import 'vegetation.dart';

/// `a` mixed with `b` (`0xRRGGBB`), `k` = share of `b`.
int mixRgb(int a, int b, double k) {
  int ch(int shift) {
    final x = (a >> shift) & 0xff, y = (b >> shift) & 0xff;
    return (x + (y - x) * k).round().clamp(0, 255);
  }

  return ch(16) << 16 | ch(8) << 8 | ch(0);
}

/// Autumn leaves (dark, mid, light) and spring blossoms (mid, light), by
/// variant, so the trees of one wood are not all alike.
const _autumn = [
  (0x8A3414, 0xC8581C, 0xF08C34),
  (0x6E1A1A, 0xA82C24, 0xD8503A),
  (0x8A5A14, 0xC88E20, 0xF2C440),
];
const _blossom = [(0xD878A8, 0xFBC4DE), (0xA8C890, 0xFDF4F8)];

/// The colours of [species] (its [variant]) in [season]
/// (weather_seasons.md § 5). The outline never changes.
VegetationPalette seasonVegetation(VegetationPalette base,
    VegetationSpecies species, int variant, Season season) {
  final c = [...base.colors];
  void mix(int slot, int to, double k) =>
      c[slot - 1] = mixRgb(c[slot - 1], to, k);
  final conifer = species == VegetationSpecies.conifer;
  final leafy = !conifer && species != VegetationSpecies.dead;
  switch (season) {
    case Season.winter:
      mix(VegSlot.light, 0xFFFFFF, 0.95);
      mix(VegSlot.mid, 0xDCE8F6, leafy ? 0.8 : 0.55);
      mix(VegSlot.dark, 0x8CA4C4, leafy ? 0.6 : 0.25);
      mix(VegSlot.trunk, 0xE8F0FA,
          species == VegetationSpecies.dead ? 0.6 : 0.15);
    case Season.autumn:
      if (leafy) {
        final (dark, mid, light) = _autumn[variant % _autumn.length];
        mix(VegSlot.dark, dark, 0.9);
        mix(VegSlot.mid, mid, 0.9);
        mix(VegSlot.light, light, 0.9);
      } else if (conifer) {
        mix(VegSlot.light, 0xB09040, 0.3);
      }
    case Season.spring:
      if (leafy) {
        final (mid, light) = _blossom[variant % _blossom.length];
        mix(VegSlot.dark, 0x5FA044, 0.35);
        mix(VegSlot.mid, mid, 0.7);
        mix(VegSlot.light, light, 0.95);
      } else if (conifer) {
        mix(VegSlot.mid, 0x5CC050, 0.3);
        mix(VegSlot.light, 0x9CE070, 0.4);
      }
    case Season.summer:
      if (species != VegetationSpecies.dead) {
        mix(VegSlot.dark, 0x2C5A14, 0.4);
        mix(VegSlot.mid, 0x568A1C, 0.5);
        mix(VegSlot.light, 0xB8CC3C, 0.55);
      }
  }
  return VegetationPalette(c);
}
