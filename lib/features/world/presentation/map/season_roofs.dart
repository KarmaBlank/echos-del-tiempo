import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../../../../core/procedural/npc_variants.dart' show Rgba;
import '../../../../game_engine/rules/weather_rules.dart';
import '../../../combat/presentation/sprite_catalog.dart';
import 'map_themes.dart';

/// What each season leaves on the roofs (weather_seasons.md § 5): snow,
/// leaves, petals or a sunlit edge on top of every column of a building
/// sprite. Built once per sprite and season from its silhouette, so any
/// building works, whatever its art.
abstract final class SeasonRoofs {
  static final _cache = Expando<Map<Season, ui.Image?>>('seasonRoofs');

  /// Only the upper share of the sprite is roof.
  static const roofShare = 0.55;

  /// The cover of [im] in [season]; `null` while it is being built.
  static ui.Image? of(ui.Image im, Season season) {
    final by = _cache[im] ??= {};
    if (!by.containsKey(season)) {
      by[season] = null;
      unawaited(prepare(im, season));
    }
    return by[season];
  }

  static Future<void> prepare(ui.Image im, Season season) async {
    final data =
        await im.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    if (data == null) return;
    final px = cover(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        im.width,
        im.height,
        season);
    (_cache[im] ??= {})[season] =
        await SpriteCatalog.rgbaImage(Rgba(im.width, im.height, px));
  }

  /// Draws [im]'s cover over it ([dst] is where the sprite was drawn).
  static void draw(ui.Canvas c, ui.Image im, ui.Rect dst, Season? season) {
    if (season == null) return;
    final top = of(im, season);
    if (top == null) return;
    c.drawImageRect(
        top,
        ui.Rect.fromLTWH(0, 0, top.width.toDouble(), top.height.toDouble()),
        dst,
        SpriteCatalog.pixelPaint());
  }

  /// The cover's pixels. Pure: only over opaque pixels of [src].
  static Uint8List cover(Uint8List src, int w, int h, Season season) {
    final out = Uint8List(w * h * 4);
    final limit = (h * roofShare).floor();
    void put(int x, int y, ui.Color col) {
      if (x < 0 || y < 0 || x >= w || y >= limit) return;
      final i = (y * w + x) * 4;
      if (src[i + 3] < 200) return;
      // Premultiplied, as `rgbaImage` takes it.
      final v = col.toARGB32(), a = (v >> 24) & 0xff;
      out[i] = ((v >> 16) & 0xff) * a ~/ 255;
      out[i + 1] = ((v >> 8) & 0xff) * a ~/ 255;
      out[i + 2] = (v & 0xff) * a ~/ 255;
      out[i + 3] = a;
    }

    for (var x = 0; x < w; x++) {
      var top = 0;
      while (top < limit && src[(top * w + x) * 4 + 3] < 200) {
        top++;
      }
      if (top >= limit) continue;
      final n = (x * 7349 + 13) % 11;
      switch (season) {
        case Season.winter:
          final deep = h ~/ 10 + (x ~/ 3 * 5) % 4;
          for (var k = 0; k < deep; k++) {
            put(x, top + k,
                k == deep - 1 ? GroundPalette.roofSnowShade : GroundPalette.snow);
          }
          // Patches of snow lower down the roof.
          for (var y = top + deep + 1; y < limit; y++) {
            if (((x ~/ 4) * 7 + (y ~/ 2) * 5) % 7 == 0) {
              put(x, y, GroundPalette.roofSnowShade);
            }
          }
        case Season.autumn:
          if (n < 7) {
            put(x, top, GroundPalette.leaf);
            if (n.isEven) put(x, top + 1, GroundPalette.leafDark);
          }
          for (var y = top + 2; y < limit; y++) {
            if (((x ~/ 2) * 13 + (y ~/ 2) * 29) % 17 == 0) {
              put(x, y,
                  y % 4 < 2 ? GroundPalette.leaf : GroundPalette.leafGold);
            }
          }
        case Season.spring:
          if (n < 4) put(x, top, GroundPalette.petal);
          for (var y = top + 2; y < limit; y++) {
            if (((x ~/ 2) * 13 + (y ~/ 2) * 29) % 23 == 0) {
              put(x, y,
                  y % 4 < 2 ? GroundPalette.petal : GroundPalette.petalWhite);
            }
          }
        case Season.summer:
          put(x, top, GroundPalette.roofSun);
          put(x, top + 1, GroundPalette.roofSun);
          for (var y = top + 2; y < limit; y++) {
            put(x, y, GroundPalette.roofSunSoft);
          }
      }
    }
    return out;
  }
}
