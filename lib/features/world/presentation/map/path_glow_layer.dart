import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../../game_engine/data/light_catalog.dart';
import '../../../../game_engine/models/game_map.dart';
import '../../../../game_engine/rules/light_rules.dart';
import 'map_themes.dart';

/// Glowing plants on the path edges of an open-air dungeon at night
/// (docs/specs/lighting.md § 3.3.1). Drawn over the light layer so they
/// read as light sources; their light itself is in the light map
/// (`LightRules.pathGlowEmitters`). Positions are cached per view block.
class PathGlowLayer {
  PathGlowLayer(this.icon);

  /// Life-icon lookup (sprite manifest `vida_<id>`).
  final ui.Image? Function(String id) icon;

  static const ts = 16.0;
  static const _block = 8;

  List<(int, int)> _cells = const [];
  Object? _rows;
  int _x0 = 0, _y0 = 0, _x1 = 0, _y1 = 0;

  /// Times the positions were recomputed (perf test).
  int rebuilds = 0;

  final Paint _halo = Paint();
  final Paint _sprite = Paint()..filterQuality = FilterQuality.none;

  /// Draws the plants of [map] inside [view] with the night [dark] (0–1).
  void draw(Canvas c, GameMap map, Rect view, double dark, {double t = 0}) {
    final spec = kPathGlows[map.theme];
    if (spec == null || dark < 0.2) return;
    final x0 = ((view.left / ts).floor() - 1) ~/ _block * _block;
    final y0 = ((view.top / ts).floor() - 1) ~/ _block * _block;
    final x1 = ((view.right / ts).ceil() + _block) ~/ _block * _block;
    final y1 = ((view.bottom / ts).ceil() + _block) ~/ _block * _block;
    if (!identical(_rows, map.rows) ||
        x0 != _x0 ||
        y0 != _y0 ||
        x1 != _x1 ||
        y1 != _y1) {
      _cells = LightRules.pathGlows(map, x0, y0, x1, y1);
      _rows = map.rows;
      _x0 = x0;
      _y0 = y0;
      _x1 = x1;
      _y1 = y1;
      rebuilds++;
    }
    if (_cells.isEmpty) return;
    final k = ((dark - 0.2) / 0.5).clamp(0.0, 1.0);
    final img = icon(spec.sprite);
    final glow = LightPalette.tints['flora'] ?? LightPalette.fallback;
    for (final (x, y) in _cells) {
      final px = x * ts, py = y * ts;
      if (px + ts < view.left ||
          py + ts < view.top ||
          px > view.right ||
          py > view.bottom) {
        continue;
      }
      // Slow pulse, out of phase per plant.
      final pulse = 0.8 + 0.2 * math.sin(t * 1.6 + (x * 7 + y * 13) * 0.7);
      final a = k * pulse;
      final cx = px + 8, cy = py + 10;
      _halo.color = glow.withValues(alpha: 0.10 * a);
      c.drawCircle(Offset(cx, cy), 9, _halo);
      _halo.color = glow.withValues(alpha: 0.22 * a);
      c.drawCircle(Offset(cx, cy), 5, _halo);
      if (img != null) {
        _sprite.color = Color.fromRGBO(255, 255, 255, 0.55 + 0.45 * a);
        c.drawImageRect(
            img,
            Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
            Rect.fromLTWH(px + 2, py + 2, 12, 12),
            _sprite);
      }
    }
  }
}
